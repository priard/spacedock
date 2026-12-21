#!/usr/bin/env python3
"""Make a GitHub cover for major and minor releases. Skip patch releases."""
# /// script
# dependencies = ["pillow>=10"]
# ///
import argparse
import hashlib
from io import BytesIO
import json
from pathlib import Path
import random
import re
import subprocess as sp

from PIL import Image, ImageDraw, ImageFont, ImageOps

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
SIZE = (1440, 560)


def needs_cover(tag):
    if not re.fullmatch(r"v\d+\.\d+\.\d+", tag):
        raise ValueError("Expected a release tag like v0.15.0")
    return tag.endswith(".0")


def highlights(changelog, tag):
    sections = re.split(r"^## ", changelog, flags=re.MULTILINE)
    section = next((s for s in sections if s.startswith(f"[{tag[1:]}] ")), "")
    lines = re.findall(r"^<!-- cover: (.+?) -->$", section, re.MULTILINE)
    if len(lines) != 1:
        raise ValueError(f"Add one <!-- cover: First point | Second point --> under [{tag[1:]}]")
    points = [p.strip() for p in lines[0].split("|")]
    if not 1 <= len(points) <= 3 or any(not 1 <= len(p) <= 28 for p in points):
        raise ValueError(f"{tag} needs 1–3 highlights of up to 28 characters each")
    return points


def font(style, size):
    path, index = sp.check_output(
        ["fc-match", "-f", r"%{file}\n%{index}", f"Inter:style={style}"], text=True
    ).splitlines()
    face = ImageFont.truetype(path, size, index=int(index))
    if face.getname()[0] != "Inter":
        raise ValueError("Install the Inter font before rendering covers")
    return face


def tint(image, degrees, shadow=None):
    if not degrees:
        return image
    hue, saturation, value = image.convert("HSV").split()

    # Shift the sunlit bands independently, keeping the night side close to the sky.
    def shift(h):
        rotation = shadow if shadow is not None and 85 < h < 205 else degrees
        return (h + round(rotation * 255 / 360)) % 256

    hue = hue.point(shift)
    result = Image.merge("HSV", (hue, saturation, value)).convert("RGB")
    if image.mode == "RGBA":
        result.putalpha(image.getchannel("A"))
    return result


def sky(tag):
    # The same tag always gets the same sky, ring angle and colourway.
    rng = random.Random(tag)
    background, planet, accent = rng.choice([
        (-32, -11, "#ffb384"), (20, 154, "#9ef2ea"), (-17, 15, "#ffce81"),
        (50, -20, "#ffac95"), (0, 0, "#67e2d4"), (12, 208, "#bcb2ff"),
        (46, -33, "#ff9bbd"), (5, 28, "#ffde8a"),
    ])
    angle = rng.uniform(-56, 32)
    canvas = tint(ImageOps.fit(Image.open(HERE / "assets/nebula.webp"), SIZE), background)
    draw = ImageDraw.Draw(canvas, "RGBA")
    for _ in range(430):
        x, y = rng.randrange(SIZE[0]), rng.randrange(SIZE[1])
        radius = rng.random() ** 5
        draw.ellipse((x, y, x + 2*radius, y + 2*radius), (215, 235, 255, int(35 + 120*radius)))

    # Draw fine lines at double resolution. Keep the moons clear of the rings.
    overlay = Image.new("RGBA", (SIZE[0]*2, SIZE[1]*2))
    pen = ImageDraw.Draw(overlay)
    for r in (500, 670, 692):
        pen.ellipse((2140-r, 560-r, 2140+r, 560+r), outline=(197, 229, 255, 50), width=2)
    side = 1 if angle > -22 else -1
    for x, y, r in [(-580, -335*side, 11), (-140, 480*side, 6), (400, 300*side, 8)]:
        x, y = 2140 + x, 560 + y
        pen.ellipse((x-r, y-r, x+r, y+r), fill=accent)
    for i, colour in enumerate(("#ff6035", "#ff9851", "#ffdfa1")):
        x = 152 + 42*i
        pen.polygon([(x, 168), (x+24, 112), (x+50, 112), (x+26, 168)], colour)
    overlay = overlay.resize(SIZE, Image.Resampling.LANCZOS)
    canvas.paste(overlay, mask=overlay)
    globe = tint(Image.open(HERE / "assets/planet.webp"), planet, background)
    globe = globe.resize((803, 472)).rotate(angle, Image.Resampling.BICUBIC, expand=True)
    canvas.paste(globe, (1070 - globe.width // 2, 280 - globe.height // 2), globe)
    return canvas, accent


def render(tag, points):
    canvas, accent = sky(tag)
    draw = ImageDraw.Draw(canvas)
    label = font("Bold", 30)
    x = 162
    for word, colour in (("SPACEDOCK", "#ffbe83"), ("/", "#86a4ad"), ("OMARCHY", "#d9e7ef")):
        for letter in word:
            draw.text((x, 81), letter, colour, label, anchor="ls")
            x += draw.textlength(letter, label) + 2.5
        x += 16
    title = font("ExtraBold", 162)
    if draw.textlength(tag, title) > 592:
        title = title.font_variant(size=int(162 * 592 / draw.textlength(tag, title)))
    draw.text((72, 254), tag, "#fff1da", title, anchor="ls")
    body = font("SemiBold", 42)
    arrow = label.font_variant(size=54)
    for i, point in enumerate(points):
        if draw.textlength(point, body) > 584:
            raise ValueError(f"Shorten this highlight to fit the cover: {point!r}")
        y = 401 + 69 * (i - (len(points)-1)/2)
        draw.text((76, y+16), "›", accent, arrow, anchor="ls")
        draw.text((118, y+15), point, "#f5f8ff", body, anchor="ls")
    return canvas


def with_cover(body, tag, points, url):
    alt = " · ".join([f"Spacedock {tag}", *points])
    alt = re.sub(r"([\\\[\]])", r"\\\1", alt)
    image = f"![{alt}]({url})"
    # Only replace our cover at the start of the notes. Leave other images alone.
    prefix = url.rsplit("/", 1)[0]
    repo = prefix.removeprefix("https://github.com/").split("/releases/download/")[0]
    legacy = f"https://raw.githubusercontent.com/{repo}/{tag}/docs/screenshots/spacedock.png"
    previous = re.escape(f"{prefix}/spacedock-{tag}-") + r"[0-9a-f]{12}\.png"
    first = re.match(r"!\[(?:\\.|[^\]\\\r\n])*\]\(([^)\r\n]+)\)(?=\r?\n|$)", body)
    if first and (first[1] == legacy or re.fullmatch(previous, first[1])):
        return image + body[first.end():]
    return image + ("\n\n" + body if body else "")


def publish(tag, points, output):
    releases = "repos/{owner}/{repo}/releases"

    def fetch():
        return json.loads(sp.check_output(["gh", "api", f"{releases}/tags/{tag}"], cwd=ROOT))

    release = fetch()
    if not any(asset["name"] == output.name for asset in release["assets"]):
        sp.run(["gh", "release", "upload", tag, output], cwd=ROOT, check=True)
        release = fetch()
    asset = next(a for a in release["assets"] if a["name"] == output.name)
    body = with_cover(release["body"] or "", tag, points, asset["browser_download_url"])
    if body != release["body"]:
        sp.run(["gh", "api", "--silent", "--method", "PATCH", f"{releases}/{release['id']}",
                "--input", "-"], input=json.dumps({"body": body}), text=True, cwd=ROOT, check=True)
    return release["html_url"]


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tag")
    parser.add_argument("--out", type=Path, default=Path.home() / "Pictures/Spacedock/Releases")
    parser.add_argument("--publish", action="store_true", help="Attach the PNG and update the GitHub release")
    args = parser.parse_args(argv)
    try:
        if not needs_cover(args.tag):
            print(f"Skipping cover for patch release {args.tag}.")
            return
        points = highlights((ROOT / "CHANGELOG.md").read_text(), args.tag)
        cover = render(args.tag, points)
    except ValueError as error:
        parser.error(str(error))
    args.out.mkdir(parents=True, exist_ok=True)
    # Content-addressed names let retries reuse uploaded images without deleting live assets.
    data = BytesIO()
    cover.save(data, format="PNG")
    digest = hashlib.sha256(data.getvalue()).hexdigest()[:12]
    output = args.out.resolve() / f"spacedock-{args.tag}-{digest}.png"
    output.write_bytes(data.getvalue())
    print(output)
    if args.publish:
        print(publish(args.tag, points, output))


if __name__ == "__main__":
    main()
