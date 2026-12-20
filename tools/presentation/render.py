#!/usr/bin/env python3
"""Render Spacedock scenes on a private software display. No desktop session required."""
import argparse
from contextlib import contextmanager
import json
from pathlib import Path
import re
import shutil
import subprocess as sp
import tempfile
import time

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
OMARCHY = Path("/usr/share/omarchy")
FPS = 20
STILLS = ("cover", "compare")
SCENES = (*STILLS, "tailscale", "workspaces")


def validate(scene):
    def line(value):
        return isinstance(value, str) and value.strip() and len(value.splitlines()) == 1

    if not isinstance(scene, dict) or scene.get("type") not in SCENES:
        raise ValueError(f"Expected a scene of type {', '.join(SCENES)}")
    kind = scene["type"]
    apps, active = scene.get("apps"), scene.get("active")
    if not isinstance(apps, list) or not apps or not all(isinstance(ws, list) for ws in apps):
        raise ValueError("Provide one list of icon names per workspace in apps")
    if type(active) is not int or not 1 <= active <= len(apps):
        raise ValueError("Set active to a workspace number starting at 1")
    for ws in apps:
        for key in ws:
            if not isinstance(key, str) or not re.fullmatch(r"[a-zA-Z0-9._+-]+", key):
                raise ValueError(f"Invalid icon name {key!r}")
    if not line(scene.get("label")) or ("alt" in scene and not line(scene["alt"])):
        raise ValueError("Use a short label and an optional plain text alt description")
    if kind in STILLS and not line(scene.get("title")):
        raise ValueError("Provide a title for the still")
    if kind == "cover" and not line(scene.get("accent")):
        raise ValueError("Provide an accent line for the cover")
    rows = scene.get("rows") if kind == "compare" else [scene]
    if not isinstance(rows, list) or len(rows) != (3 if kind == "compare" else 1):
        raise ValueError("A comparison needs three rows")
    for row in rows:
        if not isinstance(row, dict) or not line(row.get("label")):
            raise ValueError("Give each row a label")
        if type(row.get("size")) is not int or not 24 <= row["size"] <= 64:
            raise ValueError("Set the icon size to an integer from 24 to 64")
        if row.get("density", "compact") not in ("relaxed", "compact", "dense"):
            raise ValueError("Choose relaxed, compact or dense spacing")
        if type(row.get("foldSingle", False)) is not bool:
            raise ValueError("foldSingle must be true or false")
    if kind in STILLS:
        return
    cues = scene.get("cues")
    if not isinstance(cues, list) or not cues:
        raise ValueError("Animated scenes need caption cues")
    previous = -1
    for cue in cues:
        if (not isinstance(cue, list) or not 3 <= len(cue) <= 5
                or type(cue[0]) not in (int, float) or not previous < cue[0]
                or (previous == -1 and cue[0] != 0) or not line(cue[1]) or not line(cue[2])
                or (len(cue) >= 4 and type(cue[3]) is not bool)
                or (len(cue) == 5 and (type(cue[4]) is not int or not 1 <= cue[4] <= 640))):
            raise ValueError(f"Invalid caption cue {cue!r}. Start at 0 and use increasing timestamps")
        previous = cue[0]


@contextmanager
def process(args, env, log):
    proc = sp.Popen(args, env=env, stdout=log, stderr=sp.STDOUT, cwd=env["HOME"])
    try:
        yield proc
    finally:
        proc.terminate()
        try:
            proc.wait(timeout=3)
        except sp.TimeoutExpired:
            proc.kill()
            proc.wait()


def wait_for(proc, condition):
    for _ in range(300):
        value = condition()
        if value:
            return value
        if proc.poll() is not None:
            break
        time.sleep(.02)
    raise RuntimeError(f"{proc.args[0]} failed to start the scene")


def prepare(home, scene):
    # Start with an empty environment. Do not inherit any display, bus, or IPC socket.
    env = dict(HOME=str(home), XDG_RUNTIME_DIR=str(home), XDG_CACHE_HOME=str(home / "cache"),
               DBUS_SESSION_BUS_ADDRESS=f"unix:path={home}/unused", LANG="C.UTF-8",
               PATH=f"{home}/bin:{OMARCHY}/bin:/usr/bin", OMARCHY_PATH=str(OMARCHY),
               QT_QUICK_BACKEND="software", QT_QPA_PLATFORM="wayland", QS_DISABLE_FILE_WATCHER="1",
               WLR_BACKENDS="headless", WLR_RENDERER="pixman", WLR_HEADLESS_OUTPUTS="1",
               WLR_LIBINPUT_NO_DEVICES="1", SCENE=json.dumps(scene))
    (home / "bin").mkdir()
    (home / "bin/hyprctl").symlink_to("/usr/bin/true")
    theme = home / ".local/state/omarchy/current/theme"
    theme.mkdir(parents=True)
    shutil.copy(HERE / "colors.toml", theme)
    (theme / "shell.toml").write_text('[bar]\ntext = "#cdd6ee"\n[popups]\nborder = "#3a4360"\n')
    sp.run(["bash", ROOT / "scripts/icon-set.sh", "papercraft"], env=env, check=True, stdout=sp.DEVNULL)
    icons = Path(env["XDG_CACHE_HOME"]) / "spacedock/icons/papercraft"
    for key in {key for ws in scene["apps"] for key in ws}:
        if not (icons / f"{key}.svg").is_file():
            raise ValueError(f"No Papercraft icon found for {key!r}")
    demo = home / "demo"
    dock = demo / "Dock"
    dock.mkdir(parents=True)
    (demo / "Commons").symlink_to(OMARCHY / "shell/Commons")
    (demo / "assets").symlink_to(HERE / "assets")
    for path in [*ROOT.glob("*.qml"), *ROOT.glob("*.js")]:
        shutil.copy(path, dock)
    # Both bottom-anchored surfaces need the same inset for the film's lower margin.
    overlay = dock / "DockOverlay.qml"
    anchor = "  screen: dockWindow.screen"
    source = overlay.read_text()
    if source.count(anchor) != 1:
        raise RuntimeError("Check DockOverlay screen placement before rendering")
    overlay.write_text(source.replace(anchor, anchor + "\n  margins.bottom: dockWindow.margins.bottom"))
    for path in HERE.glob("*.qml"):
        shutil.copy(path, demo)
    return env


def record(home, scene, output):
    env = prepare(home, scene)
    size = "2560x1440" if scene["type"] == "compare" else "1280x720"
    (home / "sway.conf").write_text(f"xwayland disable\nswaybg_command -\noutput * mode {size} scale 2\n")
    log = home / "session.log"
    with log.open("w") as stream, process(["sway", "-c", "sway.conf"], env, stream) as sway:
        socket = wait_for(sway, lambda: next((s for s in home.glob("wayland-*") if s.is_socket()), None))
        env["WAYLAND_DISPLAY"] = socket.name
        with process(["quickshell", "--no-color", "-p", str(home / "demo")], env, stream) as qs:
            ready = wait_for(qs, lambda: next((line for line in log.read_text().splitlines()
                                              if "STAGE_READY " in line), None))
            start, duration = map(float, ready.split("STAGE_READY ")[1].split())
            start = time.monotonic() + (start/1000 - time.time())
            if not duration:
                sp.run(["grim", home / "still.png"], env=env, check=True)
                result = home / "still.png"
            else:
                result = home / "loop.gif"
                encode(env, start, duration, result)
            messages = log.read_text()
            if "STAGE_OK" not in messages or "ERROR" in messages or "WARN scene" in messages:
                raise RuntimeError("Unexpected scene state")
    shutil.copyfile(result, output)


def encode(env, start, duration, dest):
    # A single palette and a fixed dither pattern keep the sky still across frames.
    graph = ("scale=960:540:flags=lanczos,split[v][p];[p]palettegen[pal];"
             "[v][pal]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle")
    cmd = ["ffmpeg", "-v", "error", "-f", "image2pipe", "-vcodec", "ppm", "-framerate", str(FPS),
           "-i", "-", "-vf", graph, "-loop", "0", str(dest)]
    with sp.Popen(cmd, stdin=sp.PIPE) as encoder:
        for index in range(round(duration * FPS)):
            due = start + index / FPS
            time.sleep(max(0, due - time.monotonic()))
            sp.run(["grim", "-t", "ppm", "-"], env=env, stdout=encoder.stdin, check=True)
        encoder.stdin.close()
        if encoder.wait():
            raise RuntimeError("GIF encoding failed")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("scene", help=f"{', '.join(SCENES)}, or a JSON file")
    parser.add_argument("--out", type=Path, default=Path.home() / "Pictures/Spacedock")
    args = parser.parse_args()
    if args.scene not in SCENES and not args.scene.endswith(".json"):
        parser.error("Pass a built-in scene name or the path to a .json file")
    file = HERE / (args.scene + ".json") if args.scene in SCENES else Path(args.scene)
    try:
        scene = json.loads(file.read_text())
        validate(scene)
    except (OSError, ValueError) as error:
        parser.error(str(error))
    suffix = "png" if scene["type"] in STILLS else "gif"
    args.out.mkdir(parents=True, exist_ok=True)
    output = args.out / f"{file.stem}.{suffix}"
    with tempfile.TemporaryDirectory(prefix="spacedock-stage-", dir="/tmp") as work:
        home = Path(work)
        try:
            record(home, scene, output)
        except ValueError as error:
            parser.error(str(error))
        except Exception:
            if (home / "session.log").exists():
                print((home / "session.log").read_text())
            raise
    print(output)
    if "alt" in scene:
        description = output.with_suffix(".alt.txt")
        description.write_text(scene["alt"] + "\n")
        print(description)


if __name__ == "__main__":
    main()
