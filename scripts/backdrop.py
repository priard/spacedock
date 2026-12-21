"""Sample the wallpaper at the dock edge without publishing its path."""
import hashlib
import os
import resource
import stat
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from previews import CACHE, MIB, enter_private_dir, safe_open


def valid(tone):
    parts = tone.split(b" ")
    return len(parts) == 3 and all(1 <= len(p) <= 3 and p.isdigit() and int(p) <= 255 for p in parts)


def cached(key):
    try:
        with open("backdrop", "rb", opener=safe_open) as f:
            st = os.fstat(f.fileno())
            if not stat.S_ISREG(st.st_mode) or st.st_uid != os.getuid() or st.st_nlink != 1:
                return
            if st.st_mode & 0o077:
                os.fchmod(f.fileno(), 0o600)
            if st.st_size > 80:
                return
            data = f.read(81)
            if len(data) <= 80 and data.startswith(key + b"\n"):
                tone = data[len(key) + 1:].rstrip(b"\n")
                if valid(tone):
                    return tone
    except OSError:
        pass


def publish(key, tone):
    import tempfile
    fd, path = tempfile.mkstemp(prefix=".backdrop-", dir=".")
    try:
        with os.fdopen(fd, "wb") as file:
            file.write(key + b"\n" + tone + b"\n")
        os.replace(os.path.basename(path), "backdrop")
    finally:
        try:
            os.unlink(os.path.basename(path))
        except FileNotFoundError:
            pass


def sample(w, h, edge="bottom"):
    gravity = {"top": "north", "bottom": "south", "left": "west", "right": "east"}[edge]
    crop = "50%x10%" if edge in ("top", "bottom") else "10%x50%"
    if not (8 <= int(w) <= 65536 and 8 <= int(h) <= 65536):
        return
    size = f"{int(w) // 8}x{int(h) // 8}"
    bg = os.path.realpath(os.path.expanduser("~/.local/state/omarchy/current/background"))
    if bg.lower().endswith((".mp4", ".m4v", ".webm", ".mkv", ".mov", ".avi")):
        return
    with open(bg, "rb", opener=safe_open) as file:
        st = os.fstat(file.fileno())
        if not stat.S_ISREG(st.st_mode) or not 0 < st.st_size <= 64 * MIB:
            return
        stamp = (st.st_dev, st.st_ino, st.st_mtime_ns, st.st_ctime_ns, st.st_size, size, gravity)
        key = hashlib.sha256(repr(stamp).encode()).hexdigest().encode()
        os.umask(0o077)
        os.makedirs(CACHE, mode=0o700, exist_ok=True)
        enter_private_dir(os.path.join(CACHE, "spacedock"))
        tone = cached(key)
        if not tone:
            resource.setrlimit(resource.RLIMIT_AS, (768 * MIB, 768 * MIB))
            args = ["/usr/bin/timeout", "-k", "1", "3", "magick", "-limit", "thread", "2",
                    "-limit", "time", "3", "-limit", "list-length", "2", "-limit", "width", "8192",
                    "-limit", "height", "8192", "-limit", "area", "36MP", "-limit", "memory", "512MiB",
                    "-limit", "map", "0", "-limit", "disk", "0", f"/proc/self/fd/{file.fileno()}[0]",
                    "-thumbnail", size + "^", "-gravity", "center", "-extent", size,
                    "-gravity", gravity, "-crop", crop + "+0+0", "+repage", "-resize", "1x1!",
                    "-format", "%[fx:round(255*r)] %[fx:round(255*g)] %[fx:round(255*b)]", "info:"]
            with subprocess.Popen(args, pass_fds=(file.fileno(),), stdin=subprocess.DEVNULL,
                                  stderr=subprocess.DEVNULL, stdout=subprocess.PIPE) as proc:
                tone = proc.stdout.read(12)
                proc.stdout.close()
                if proc.wait() or not valid(tone):
                    return
            publish(key, tone)
        print(tone.decode("ascii"))


if __name__ == "__main__":
    try:
        sample(*sys.argv[1:])
    except (OSError, KeyError, TypeError, ValueError):
        pass  # The theme colour is the fallback.
