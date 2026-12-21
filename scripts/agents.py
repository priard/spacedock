#!/usr/bin/env python3
"""Read the dock's agent data as JSON."""

import _json
import _stat
import posix
import sys
import time

PROC = "/proc"
PROCS_PER_WINDOW = 256
TASKS_PER_WINDOW = 512
MAX_WINDOWS = 128
MAX_DEPTH = 10
MAX_SESSIONS = 16
SNAPSHOT_CAP = 2 * 1024 * 1024
MENU_ROWS = 8

_SESSION_CHARS = frozenset("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._-")
_PANE_CHARS = _SESSION_CHARS | frozenset(":")
_URI_SAFE = frozenset("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~/")
_SIMPLE_INTERPRETERS = frozenset(("node", "nodejs", "bun", "deno", "python", "python3"))
_SIMPLE_INTERPRETERS_B = frozenset(s.encode() for s in _SIMPLE_INTERPRETERS)

AGENT_IDS = frozenset((
    "claude", "codex", "grok", "opencode", "agy", "copilot", "crush",
    "cursor-agent", "hermes", "muse", "omp", "ori", "pi", "kimi", "qwen",
    "dsh", "mcode", "freebuff", "kilo", "devin", "amp", "openclaw",
))
_AGENT_BYTES = {a.encode(): a for a in AGENT_IDS}
AGENT_PREFIXES = tuple(name + "-" for name in AGENT_IDS)
_AGENT_PREFIXES_B = tuple(p.encode() for p in AGENT_PREFIXES)
_HOSTS_B = frozenset(name[:15].encode() for name in (
    "ghostty", "kitty", "alacritty", "foot", "footclient", "wezterm", "wezterm-gui",
    "konsole", "gnome-terminal-server", "gnome-terminal", "kgx", "xfce4-terminal",
    "tilix", "xterm", "st", "uxterm", "urxvt", "rio", "cosmic-term", "ptyxis",
    "terminator", "terminology", "contour", "warp-terminal", "tabby", "qterminal",
    "code", "code-oss", "codium", "cursor", "zed", "zed-editor", "antigravity",
))
_enc_str = _json.encode_basestring_ascii


def _env(name):
    os_mod = sys.modules.get("os")
    if os_mod is not None:
        return os_mod.environ.get(name, "")
    val = posix.environ.get(name.encode())
    return val.decode("utf-8", "surrogateescape") if val else ""


def _uri_quote_path(path):
    if _URI_SAFE.issuperset(path):
        return path
    return "".join(c if c in _URI_SAFE else "".join(f"%{b:02X}" for b in c.encode("utf-8", "surrogateescape")) for c in path)


def _is_session_name(s):
    return 1 <= len(s) <= 64 and _SESSION_CHARS.issuperset(s)


def _is_pane_id(s):
    return 1 <= len(s) <= 64 and s[0].isascii() and s[0].isalnum() and _PANE_CHARS.issuperset(s)


def _is_interpreter(s):
    return s in _SIMPLE_INTERPRETERS or (s.startswith("python3.") and len(s) > 8 and s[8:].isascii() and s[8:].isdigit())


def _is_versioned_b(b):
    t = b[1:] if b.startswith(b"v") else b
    dot = t.find(b".")
    return dot > 0 and t[:dot].isdigit()


def _base(path, sep="/"):
    i = path.rfind(sep)
    return path[i + 1:] if i >= 0 else path


def _dumps(value):
    t = type(value)
    if t is dict:
        return "{" + ",".join(_enc_str(str(k)) + ":" + _dumps(v) for k, v in value.items()) + "}"
    if t is list:
        return "[" + ",".join(_dumps(v) for v in value) + "]"
    if t is str:
        return _enc_str(value)
    if t is int:
        return str(value)
    if value is None:
        return "null"
    if t is bool:
        return "true" if value else "false"
    import json
    return json.dumps(value, separators=(",", ":"))


def read(path, limit):
    try:
        fd = posix.open(path, posix.O_RDONLY)
        try:
            return posix.read(fd, limit)
        finally:
            posix.close(fd)
    except OSError:
        return b""


def is_host(window):
    return read(f"{PROC}/{window}/comm", 64).strip().lower() in _HOSTS_B


def scan_window(window, boundaries, want_logo):
    logo = session = None
    seen = {window}
    stopped = set()
    queue = [(window, 0)]
    budget = TASKS_PER_WINDOW
    for pid, depth in queue:
        if pid != window:
            boundary = identify(pid)
            if boundary is not None:
                agent, client = boundary
                if want_logo and agent and not logo:
                    logo = agent
                session = session or client
                if session and (logo or not want_logo):
                    break
                continue
        if not budget or depth >= MAX_DEPTH:
            continue
        try:
            with posix.scandir(f"{PROC}/{pid}/task") as tasks:
                for task in tasks:
                    if not budget:
                        break
                    budget -= 1
                    for token in read(f"{task.path}/children", 4096).split():
                        if not token.isdigit() or len(token) > 10:
                            continue
                        child = int(token)
                        if child <= 1 or child in seen:
                            continue
                        if child in boundaries:
                            stopped.add(child)
                            continue
                        seen.add(child)
                        queue.append((child, depth + 1))
                        if len(queue) > PROCS_PER_WINDOW:
                            budget = 0
                            break
        except OSError:
            pass
    seen.discard(window)
    return logo, session, {"children": sorted(seen), "boundaries": sorted(stopped)}


def herdr_session(argv):
    if not argv or _base(argv[0]) != "herdr":
        return None
    if len(argv) == 4 and argv[1:3] == ["session", "attach"]:
        argv = [argv[0], "--session", argv[3]]
    session = None
    args = iter(argv[1:])
    for arg in args:
        if arg == "--handoff":
            continue
        if session is not None:
            return None
        if arg == "--session":
            session = next(args, "")
        elif arg.startswith("--session="):
            session = arg.split("=", 1)[1]
        else:
            return None
    if session is None:
        return "default"
    return session if _is_session_name(session) and not session.startswith("-") else None


def identify(pid):
    comm_b = read(f"{PROC}/{pid}/comm", 64).removesuffix(b"\n")
    hit = _AGENT_BYTES.get(comm_b)
    if hit is not None:
        return hit, None
    if comm_b != b"herdr" and not (
        comm_b in _SIMPLE_INTERPRETERS_B or comm_b == b"MainThread"
        or (comm_b.startswith(b"python3.") and len(comm_b) > 8 and comm_b[8:].isdigit())
        or comm_b.startswith(_AGENT_PREFIXES_B) or _is_versioned_b(comm_b)
    ):
        return None
    raw = read(f"{PROC}/{pid}/cmdline", 4097)
    if comm_b == b"herdr":
        if len(raw) > 4096 or not raw.endswith(b"\0"):
            return None, None
        return None, herdr_session(raw[:-1].decode(errors="replace").split("\0"))
    argv = raw.split(b"\0", 2)[:-1]
    names = [_base(a, b"/").decode(errors="replace") for a in argv]
    if names and names[0] in AGENT_IDS:
        return names[0], None
    comm = comm_b.decode(errors="replace")
    if len(names) == 2 and (_is_interpreter(comm) or _is_interpreter(names[0])) and names[1] in AGENT_IDS:
        return names[1], None
    return None


def read_snapshot(cmd, deadline):
    import select
    import subprocess
    data = bytearray()
    with subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL) as proc:
        try:
            while len(data) <= SNAPSHOT_CAP:
                left = deadline - time.monotonic()
                if left <= 0 or not select.select([proc.stdout], [], [], left)[0]:
                    return None
                chunk = posix.read(proc.stdout.fileno(), min(65536, SNAPSHOT_CAP + 1 - len(data)))
                if not chunk:
                    return data if proc.wait(timeout=max(0, deadline - time.monotonic())) == 0 else None
                data.extend(chunk)
        finally:
            if proc.poll() is None:
                proc.kill()
    return None


def snapshot(session, deadline, want_rows, pane_id=None):
    import json
    import subprocess
    cmd = ["herdr"] + ([] if session == "default" else ["--session", session]) + ["api", "snapshot"]
    try:
        agents = json.loads(read_snapshot(cmd, deadline))["result"]["snapshot"]["agents"]
    except (OSError, subprocess.SubprocessError, ValueError, KeyError, TypeError, RecursionError):
        return None
    if not isinstance(agents, list):
        return None
    ranks = {"blocked": 3, "working": 2, "done": 1}
    valid = [a for a in agents if isinstance(a, dict) and isinstance(a.get("agent"), str)
             and _is_session_name(a["agent"]) and (pane_id is None or a.get("pane_id") == pane_id)]
    if len(valid) > MENU_ROWS:
        valid.sort(key=lambda a: ranks.get(str(a.get("agent_status")), 0), reverse=True)
    result = []
    for a in valid[:MENU_ROWS]:
        status = a.get("agent_status")
        row = {"agent": a["agent"], "agent_status": status if status in ("working", "blocked", "done") else ""}
        if want_rows:
            title, cwd, pane = a.get("terminal_title_stripped"), a.get("cwd"), a.get("pane_id")
            if not isinstance(title, str) or not title:
                title = _base(cwd) if isinstance(cwd, str) else ""
            row["title"] = title[:128]
            row["pane_id"] = pane if isinstance(pane, str) and _is_pane_id(pane) else ""
        result.append(row)
    return result


def _t3_env_id(userdata):
    path = userdata.rstrip("/") + "/environment-id"
    try:
        fd = posix.open(path, posix.O_RDONLY | posix.O_NONBLOCK | getattr(posix, "O_NOFOLLOW", 0))
        try:
            if not _stat.S_ISREG(posix.fstat(fd).st_mode):
                return None
            raw = posix.read(fd, 129)
        finally:
            posix.close(fd)
    except OSError:
        return None
    if len(raw) > 128:
        return None
    try:
        env = raw.decode("ascii").strip()
    except UnicodeDecodeError:
        return None
    if not (1 <= len(env) <= 128) or not env[0].isalnum() or not _PANE_CHARS.issuperset(env):
        return None
    return env


_T3_COLORS = frozenset((
    "gray", "red", "orange", "amber", "yellow", "lime", "green", "emerald", "teal",
    "cyan", "sky", "blue", "indigo", "violet", "purple", "fuchsia", "pink", "rose",
))
_FAVICON_CANDIDATES = ("favicon.png", "public/favicon.png", "web/public/favicon.png",
                       "app/icon.png", "src/app/icon.png", "assets/icon.png", "assets/logo.png")
_FAVICON_CAP = 64 * 1024


def _parse_project_icon(raw):
    if not isinstance(raw, str) or not raw or len(raw) > 256:
        return None
    import json
    try:
        data = json.loads(raw)
    except ValueError:
        return None
    if not isinstance(data, dict):
        return None
    kind = data.get("kind")
    if kind == "emoji":
        emoji = data.get("emoji")
        if isinstance(emoji, str):
            emoji = emoji.strip()
            if 1 <= len(emoji) <= 16 and all(ord(c) >= 32 for c in emoji):
                return {"kind": "emoji", "emoji": emoji}
        return None
    color = data.get("color")
    color = color if isinstance(color, str) and color in _T3_COLORS else None
    if kind == "monogram":
        text = data.get("text")
        if isinstance(text, str):
            text = text.strip()
            if 1 <= len(text) <= 8 and all(ord(c) >= 32 for c in text):
                out = {"kind": "monogram", "text": text}
                if color:
                    out["color"] = color
                return out
        return None
    if kind == "lucide":
        legacy = data.get("monogramText") or data.get("monogram")
        out = {"kind": "monogram"}
        if isinstance(legacy, str):
            legacy = legacy.strip()
            if 1 <= len(legacy) <= 8 and all(ord(c) >= 32 for c in legacy):
                out["text"] = legacy
        if color:
            out["color"] = color
        return out if len(out) > 1 else None
    return None


def _project_png(data):
    """Pass only small, single-frame PNGs without arbitrary metadata to Qt."""
    import binascii
    import struct
    import zlib
    if not data.startswith(b"\x89PNG\r\n\x1a\n\0\0\0\rIHDR") or len(data) < 33:
        return None
    width, height, depth, color, compression, filtering, interlace = struct.unpack(">IIBBBBB", data[16:29])
    channels = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}.get(color)
    if (not channels or not 1 <= width <= 256 or not 1 <= height <= 256
            or depth not in (1, 2, 4, 8, 16) or compression or filtering or interlace):
        return None
    pixels = bytearray()
    clean = bytearray(data[:8])
    i = 8
    for _ in range(256):
        length = int.from_bytes(data[i:i+4], "big")
        kind = data[i+4:i+8]
        end = i + length + 12
        if end > len(data) or zlib.crc32(data[i+4:end-4]) != int.from_bytes(data[end-4:end], "big"):
            return None
        if kind == b"IDAT":
            pixels.extend(data[i+8:end-4])
        elif kind == b"IHDR" and i != 8:
            return None
        elif kind == b"IEND":
            if length or not pixels:
                return None
            expected = (1 + (width * channels * depth + 7) // 8) * height
            inflater = zlib.decompressobj()
            try:
                if len(inflater.decompress(pixels, expected + 1)) != expected or not inflater.eof:
                    return None
            except zlib.error:
                return None
            clean.extend(data[i:end])
            return {"kind": "png", "data": binascii.b2a_base64(clean, newline=False).decode("ascii")}
        if kind in (b"IHDR", b"PLTE", b"tRNS", b"IDAT"):
            clean.extend(data[i:end])
        i = end
    return None


def _resolve_favicon(workspace_root, favicon_path):
    if not isinstance(workspace_root, str) or not workspace_root.startswith("/") or "\0" in workspace_root:
        return None
    base = workspace_root.rstrip("/")
    if not base:
        return None
    candidates = list(_FAVICON_CANDIDATES)
    if isinstance(favicon_path, str) and "\0" not in favicon_path and len(favicon_path) <= 1024:
        candidates.insert(0, favicon_path.removeprefix(base + "/"))
    flags = posix.O_RDONLY | posix.O_NONBLOCK | posix.O_NOFOLLOW | posix.O_NOCTTY
    try:
        root = posix.open(base, flags | posix.O_DIRECTORY)
    except OSError:
        return None
    try:
        for relative in candidates:
            parts = relative.split("/")
            if not relative.lower().endswith(".png") or any(p in ("", ".", "..") for p in parts):
                continue
            fd = root
            try:
                for i, part in enumerate(parts):
                    child = posix.open(part, flags | (posix.O_DIRECTORY if i < len(parts) - 1 else 0), dir_fd=fd)
                    if fd != root:
                        posix.close(fd)
                    fd = child
                st = posix.fstat(fd)
                if _stat.S_ISREG(st.st_mode) and st.st_nlink == 1 and 0 < st.st_size <= _FAVICON_CAP:
                    data = posix.read(fd, _FAVICON_CAP + 1)
                    if len(data) == st.st_size:
                        icon = _project_png(data)
                        if icon:
                            return icon
            except OSError:
                continue
            finally:
                if fd != root:
                    posix.close(fd)
    finally:
        posix.close(root)
    return None


def _abs_path(path):
    if path.startswith("/") and "/." not in path and "//" not in path:
        return path
    import os
    return os.path.abspath(path)


def t3_threads(thread_id=None):
    home = _env("T3CODE_HOME")
    if not home:
        user_home = _env("HOME")
        if user_home:
            home = user_home.rstrip("/") + "/.t3"
        else:
            import os
            home = os.path.expanduser("~/.t3")
    home_abs = _abs_path(home).rstrip("/") or "/"
    userdata = home_abs + "/userdata"
    path = userdata + "/statev2.sqlite"
    try:
        posix.stat(path)
    except OSError:
        return None
    import sqlite3
    vis = (" WHERE t.deleted_at IS NULL AND t.archived_at IS NULL"
           " AND json_extract(t.payload_json,'$.lineage.parentThreadId') IS NULL")
    try:
        db = sqlite3.connect("file://" + _uri_quote_path(path) + "?mode=ro", uri=True, timeout=1)
        try:
            deadline = time.monotonic() + 1
            db.set_progress_handler(lambda: time.monotonic() >= deadline, 10000)
            db.row_factory = sqlite3.Row
            if thread_id is not None:
                q = "SELECT t.thread_id AS id FROM orchestration_v2_projection_threads t" + vis + " AND t.thread_id=json_extract(?,'$') LIMIT 1"
                rows = [dict(row) for row in db.execute(q, (thread_id,))]
                if rows:
                    env = _t3_env_id(userdata)
                    if env:
                        rows[0]["env"] = env
                return rows
            tcols = {row[1] for row in db.execute("PRAGMA table_info(orchestration_v2_projection_threads)")}
            pcols = {row[1] for row in db.execute("PRAGMA table_info(projection_projects)")}
            has_projects = "project_id" in tcols and "project_id" in pcols and "title" in pcols
            if has_projects:
                has_root = "workspace_root" in pcols
                has_icon = "project_icon_json" in pcols
                has_fav = "favicon_path" in pcols
                scratch = home_abs + "/scratch"
                blank = "coalesce(p.title,'')='' OR p.title='No project'" + (" OR p.workspace_root=?" if has_root else "")
                proj_sel = (f",CASE WHEN {blank} THEN '' ELSE substr(p.title,1,64) END AS project"
                            f",CASE WHEN {blank} THEN '' ELSE substr(coalesce(t.project_id,''),1,128) END AS projectId"
                            + (f",CASE WHEN {blank} THEN '' ELSE substr(coalesce(p.project_icon_json,''),1,256) END AS _icon" if has_icon else "")
                            + (f",CASE WHEN {blank} THEN '' ELSE substr(coalesce(p.favicon_path,''),1,1024) END AS _fav" if has_fav else "")
                            + (f",CASE WHEN {blank} THEN '' ELSE substr(coalesce(p.workspace_root,''),1,1024) END AS _root" if has_root else ""))
                proj_join = " LEFT JOIN projection_projects p ON p.project_id=t.project_id" + (
                    " AND p.deleted_at IS NULL" if "deleted_at" in pcols else "")
                proj_out = ",project,projectId" + (",_icon" if has_icon else "") + (",_fav" if has_fav else "") + (",_root" if has_root else "")
                n_blank = 2 + int(has_icon) + int(has_fav) + int(has_root)
                params = (scratch,) * n_blank if has_root else ()
            else:
                proj_sel = proj_join = proj_out = ""
                params = ()
            q = ("WITH latest AS (SELECT thread_id,status,completed_at,max(ordinal) FROM orchestration_v2_projection_runs GROUP BY thread_id),"
                 "threads AS MATERIALIZED (SELECT t.thread_id AS id,substr(t.title,1,128) AS title,substr(r.status,1,32) AS run,"
                 "max(t.updated_at,coalesce(r.completed_at,'')) AS recent,substr(r.completed_at,1,64) AS completedAt,"
                 "t.thread_id IN (SELECT thread_id FROM orchestration_v2_projection_runtime_requests WHERE status='pending' AND kind<>'auth_refresh' AND thread_id IS NOT NULL) AS pending,"
                 "substr(json_extract(t.payload_json,'$.lastVisitedAt'),1,64) AS lastVisitedAt,"
                 "substr(json_extract(t.payload_json,'$.settledAt'),1,64) AS settledAt" + proj_sel +
                 " FROM orchestration_v2_projection_threads t LEFT JOIN latest r ON r.thread_id=t.thread_id" + proj_join + vis + "),"
                 "states AS (SELECT *,CASE WHEN pending OR run='waiting' THEN 3"
                 " WHEN run IN ('queued','preparing','starting','running') THEN 2"
                 " WHEN coalesce(settledAt,'')<>'' OR coalesce(completedAt,'')<=coalesce(lastVisitedAt,'') THEN 0"
                 " WHEN run='failed' THEN 3 WHEN run='completed' THEN 1 ELSE 0 END AS priority FROM threads)"
                 " SELECT id,title,run,pending,completedAt,lastVisitedAt,settledAt" + proj_out + ","
                 "max(priority) OVER () AS strongest,sum(priority=2) OVER () AS workingCount FROM states"
                 " ORDER BY (pending OR coalesce(run,'')='waiting') DESC,priority DESC,recent DESC LIMIT 12")
            rows = [dict(row) for row in db.execute(q, params)]
            if has_projects:
                cache = {}
                for row in rows:
                    raw_icon = row.pop("_icon", "")
                    raw_fav = row.pop("_fav", "")
                    raw_root = row.pop("_root", "")
                    pid = row.get("projectId") or ""
                    if not pid:
                        continue
                    if pid not in cache:
                        cache[pid] = _parse_project_icon(raw_icon) or _resolve_favicon(raw_root, raw_fav)
                    if cache[pid]:
                        row["projectIcon"] = cache[pid]
            return rows
        finally:
            db.close()
    except sqlite3.Error:
        return None


def session_snapshots(clients, want_rows, pane_id=None, rotating=False):
    if not clients:
        return {}, [], []
    deadline = time.monotonic() + 2
    sessions = {}
    if rotating:
        clients = clients[1:] + clients[:1]
    for attempt in range(2):
        slow = []
        for i, session in enumerate(clients):
            now = time.monotonic()
            if now >= deadline:
                return sessions, slow + clients[i:], clients[i:] if not attempt else []
            share = (deadline - now) / (len(clients) - i)
            if not attempt and rotating and i < len(clients) - 1:
                share = min(share, 1 / (len(clients) - 1))
            elif not attempt and not i:
                share = max(share, 0.5)
            until = min(deadline, now + share)
            rows = snapshot(session, until, want_rows, pane_id)
            if rows is not None:
                sessions[session] = rows
            elif time.monotonic() >= until:
                slow.append(session)
        clients = slow
    return sessions, slow, []


def scan(args):
    roots, skip = set(), set()
    target = roots
    after = 0
    pane_id = None
    for arg in args:
        if arg == "--skip":
            target = skip
        elif arg.startswith("--after=") and arg[8:].isdecimal() and len(arg[8:]) <= 10:
            after = int(arg[8:])
        elif arg.startswith("--pane="):
            pane_id = arg[7:]
        elif arg.isdecimal() and len(arg) <= 10 and int(arg) > 1:
            target.add(int(arg))
    procs, herdr, trees = {}, {}, {}
    boundaries = roots | skip
    want_logo = "--status-only" not in args
    want_rows = "--icons-only" not in args
    cand = sorted(roots - skip, key=lambda p: (p <= after, p)) if after else sorted(roots - skip)
    hosts = [pid for pid in cand if is_host(pid)]
    windows = hosts[:MAX_WINDOWS]
    resume = windows[-1] if len(hosts) > len(windows) else after
    clients = {}
    for i, window in enumerate(windows):
        agent, session, tree = scan_window(window, boundaries, want_logo)
        if agent or session:
            trees[window] = tree
        if agent:
            procs[window] = agent
        if session:
            herdr[window] = session
            clients.setdefault(session, windows[i - 1])
    names = list(clients)
    priority = names[0] if after and names else None
    sessions, slow, untried = session_snapshots(names[:MAX_SESSIONS], want_rows, pane_id, bool(priority))
    deferred = [name for name in slow if name != priority] + names[MAX_SESSIONS:]
    if deferred:
        resume = clients[deferred[0]]
    if priority in untried:
        deferred.append(priority)
    return {"procs": procs, "herdr": herdr, "sessions": sessions, "trees": trees,
            "deferredSessions": deferred, "deferred": hosts[MAX_WINDOWS:], "after": resume,
            "t3": t3_threads() if "--t3" in args else None}


def main(args):
    thread_id = next((arg[9:] for arg in args if arg.startswith("--thread=")), None)
    output = _dumps(t3_threads(thread_id) if "--t3-only" in args else scan(args))
    if len(output) > 2 * 1024 * 1024:
        sys.exit(1)
    sys.stdout.write(output)


if __name__ == "__main__":
    import _signal
    _signal.signal(_signal.SIGTERM, lambda signum, frame: sys.exit(128 + signum))
    main(sys.argv[1:])
