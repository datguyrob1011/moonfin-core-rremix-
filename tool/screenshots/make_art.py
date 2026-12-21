"""Draws the placeholder artwork that the screenshot test shows.

Every picture is generated here from sample_library.json: gradients,
soft lights and the made-up titles. Nothing is taken from a real film,
show or service.

    python3 tool/screenshots/make_art.py build/screenshot_art
"""

import json
import math
import random
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = Path(__file__).resolve().parent
FONTS = HERE.parent.parent / "assets" / "fonts"
BOLD = str(FONTS / "Roboto-Bold.ttf")
REGULAR = str(FONTS / "Roboto-Regular.ttf")


def rgb(hex_color):
    h = hex_color.lstrip("#")
    return tuple(int(h[i : i + 2], 16) for i in (0, 2, 4))


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def gradient(size, top, bottom, angle=90):
    w, h = size
    img = Image.new("RGB", size)
    px = img.load()
    rad = math.radians(angle)
    dx, dy = math.cos(rad), math.sin(rad)
    span = abs(dx) * w + abs(dy) * h
    for y in range(h):
        for x in range(w):
            t = ((x * dx + y * dy) - min(0, dx * w) - min(0, dy * h)) / span
            px[x, y] = mix(top, bottom, max(0.0, min(1.0, t)))
    return img


def fast_gradient(size, top, bottom):
    """A vertical gradient, quick enough for full-HD backdrops."""
    w, h = size
    column = Image.new("RGB", (1, h))
    for y in range(h):
        column.putpixel((0, y), mix(top, bottom, y / max(1, h - 1)))
    return column.resize(size)


def lights(img, seed, count, warm=True, max_r=None):
    """Soft out-of-focus lights, the festive kind."""
    rnd = random.Random(seed)
    w, h = img.size
    max_r = max_r or max(w, h) // 9
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    palette = (
        [(255, 214, 140), (255, 160, 120), (255, 240, 210), (190, 230, 255)]
        if warm
        else [(200, 220, 255), (160, 190, 255), (230, 230, 255)]
    )
    for _ in range(count):
        r = rnd.randint(max_r // 5, max_r)
        x, y = rnd.randint(0, w), rnd.randint(0, h)
        c = rnd.choice(palette)
        d.ellipse((x - r, y - r, x + r, y + r), fill=c + (rnd.randint(25, 70),))
    layer = layer.filter(ImageFilter.GaussianBlur(max_r // 6 + 1))
    return Image.alpha_composite(img.convert("RGBA"), layer)


def hills(img, seed, color, alpha=255):
    rnd = random.Random(seed)
    w, h = img.size
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    for i, base in enumerate((0.78, 0.86)):
        pts = [(0, h)]
        steps = 8
        for s in range(steps + 1):
            x = w * s / steps
            y = h * base + rnd.uniform(-0.05, 0.05) * h
            pts.append((x, y))
        pts.append((w, h))
        shade = mix(color, (0, 0, 0), 0.35 * i)
        d.polygon(pts, fill=shade + (alpha,))
    layer = layer.filter(ImageFilter.GaussianBlur(2))
    return Image.alpha_composite(img.convert("RGBA"), layer)


def wrap(text, font, width, draw):
    words, lines, line = text.split(), [], ""
    for word in words:
        trial = (line + " " + word).strip()
        if draw.textlength(trial, font=font) <= width or not line:
            line = trial
        else:
            lines.append(line)
            line = word
    lines.append(line)
    return lines


def title_block(img, text, box, size, color=(255, 255, 255), shadow=True):
    d = ImageDraw.Draw(img)
    x0, y0, x1, y1 = box
    font = ImageFont.truetype(BOLD, size)
    lines = wrap(text.upper(), font, x1 - x0, d)
    while len(lines) * size * 1.1 > (y1 - y0) and size > 12:
        size -= 2
        font = ImageFont.truetype(BOLD, size)
        lines = wrap(text.upper(), font, x1 - x0, d)
    total = len(lines) * size * 1.1
    y = y0 + ((y1 - y0) - total) / 2
    for line in lines:
        w = d.textlength(line, font=font)
        x = x0 + ((x1 - x0) - w) / 2
        if shadow:
            d.text((x + 2, y + 3), line, font=font, fill=(0, 0, 0, 150))
        d.text((x, y), line, font=font, fill=color)
        y += size * 1.1


def poster(item, out, seed):
    top, bottom = rgb(item["colors"][0]), rgb(item["colors"][1])
    img = fast_gradient((400, 600), mix(top, (255, 255, 255), 0.12), bottom)
    img = lights(img, seed, 14)
    img = hills(img, seed, mix(bottom, (0, 0, 0), 0.3))
    title_block(img, item["name"], (28, 330, 372, 480), 46)
    d = ImageDraw.Draw(img)
    small = ImageFont.truetype(REGULAR, 18)
    year = str(item.get("year", ""))
    w = d.textlength(year, font=small)
    d.text(((400 - w) / 2, 520), year, font=small, fill=(255, 255, 255, 190))
    img.convert("RGB").save(out / f"{item['id']}_primary.jpg", quality=88)


def backdrop(item, out, seed, size=(1920, 1080)):
    top, bottom = rgb(item["colors"][0]), rgb(item["colors"][1])
    img = fast_gradient(size, mix(top, (255, 255, 255), 0.18), bottom)
    img = lights(img, seed + 1, 40, max_r=size[0] // 10)
    img = hills(img, seed + 2, mix(bottom, (0, 0, 0), 0.4))
    img.convert("RGB").save(out / f"{item['id']}_backdrop.jpg", quality=86)


def thumb(item, out, seed, label=None):
    top, bottom = rgb(item["colors"][0]), rgb(item["colors"][1])
    img = fast_gradient((640, 360), mix(top, (255, 255, 255), 0.2), bottom)
    img = lights(img, seed + 3, 16)
    img = hills(img, seed + 4, mix(bottom, (0, 0, 0), 0.35))
    if label:
        title_block(img, label, (40, 90, 600, 250), 40)
    img.convert("RGB").save(out / f"{item['id']}_thumb.jpg", quality=86)


def logo(item, out):
    w, h = 900, 320
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    words = item["name"].upper()
    size = 132
    font = ImageFont.truetype(BOLD, size)
    lines = wrap(words, font, w - 40, d)
    while len(lines) * size * 1.05 > h - 30 and size > 30:
        size -= 6
        font = ImageFont.truetype(BOLD, size)
        lines = wrap(words, font, w - 40, d)
    total = len(lines) * size * 1.05
    y = (h - total) / 2
    shadow = Image.new("RGBA", img.size, (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    for line in lines:
        lw = d.textlength(line, font=font)
        x = (w - lw) / 2
        sd.text((x + 4, y + 6), line, font=font, fill=(0, 0, 0, 170))
        d.text((x, y), line, font=font, fill=(255, 250, 240, 255))
        y += size * 1.05
    shadow = shadow.filter(ImageFilter.GaussianBlur(6))
    img = Image.alpha_composite(shadow, img)
    img.crop(img.getbbox()).save(out / f"{item['id']}_logo.png")


def main():
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "build/screenshot_art")
    out.mkdir(parents=True, exist_ok=True)
    lib = json.loads((HERE / "sample_library.json").read_text())
    seed = 7
    for group in ("christmas_movies", "horror", "movies"):
        for item in lib[group]:
            seed += 11
            poster(item, out, seed)
            backdrop(item, out, seed)
            thumb(item, out, seed)
            if item.get("logo"):
                logo(item, out)
    for show in lib["christmas_shows"]:
        seed += 11
        poster({**show, "year": ""}, out, seed)
        backdrop(show, out, seed)
        logo(show, out)
        for i, ep in enumerate(show["episodes"]):
            thumb({"id": ep["id"], "colors": show["colors"]}, out, seed + i * 5)
    for show in lib.get("tv_shows", []):
        seed += 11
        poster(show, out, seed)
        backdrop(show, out, seed)
        if show.get("logo"):
            logo(show, out)
        for i, ep in enumerate(show["episodes"]):
            thumb({"id": ep["id"], "colors": show["colors"]}, out, seed + i * 5)
    for collection in lib.get("collections", []):
        seed += 11
        poster({**collection, "year": ""}, out, seed)
        backdrop(collection, out, seed)
    print(f"art in {out}")


if __name__ == "__main__":
    main()
