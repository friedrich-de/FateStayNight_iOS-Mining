#!/usr/bin/env python3
"""Generate the app's icon (app/Resources/Assets.xcassets/AppIcon.appiconset).

The icon is an original abstract picture drawn with Pillow - a night sky going
from deep blue to dark red, a pale moon and a plain upright blade - and uses
nothing from the game.

usage: make_icons.py [ASSETS_DIR]
"""
import json
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ASSETS = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "app", "Resources", "Assets.xcassets")

TOP = (10, 18, 58)
BOTTOM = (96, 20, 34)


def sky(size):
    img = Image.new("RGB", (size, size))
    px = img.load()
    for y in range(size):
        for x in range(size):
            t = (0.75 * y + 0.25 * x) / (size - 1)
            px[x, y] = tuple(int(TOP[i] + (BOTTOM[i] - TOP[i]) * t) for i in range(3))
    return img


def moon(size):
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    r = size * 0.11
    cx, cy = size * 0.72, size * 0.25
    draw.ellipse((cx - r * 2.2, cy - r * 2.2, cx + r * 2.2, cy + r * 2.2), fill=(220, 226, 255, 46))
    layer = layer.filter(ImageFilter.GaussianBlur(size * 0.03))
    draw = ImageDraw.Draw(layer)
    draw.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(240, 242, 255, 255))
    return layer


def blade(size):
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    cx = size * 0.44
    tip, guard, end = size * 0.14, size * 0.70, size * 0.88
    half = size * 0.028
    draw.polygon([(cx, tip), (cx + half, tip + size * 0.07), (cx + half, guard), (cx - half, guard),
                  (cx - half, tip + size * 0.07)], fill=(236, 240, 250, 255))
    draw.polygon([(cx, tip), (cx + half, tip + size * 0.07), (cx + half, guard), (cx, guard)], fill=(196, 204, 226, 255))
    draw.rounded_rectangle((cx - size * 0.13, guard, cx + size * 0.13, guard + size * 0.035), radius=size * 0.012,
                           fill=(214, 176, 88, 255))
    draw.rectangle((cx - size * 0.018, guard + size * 0.035, cx + size * 0.018, end), fill=(52, 60, 110, 255))
    draw.ellipse((cx - size * 0.03, end - size * 0.01, cx + size * 0.03, end + size * 0.05), fill=(214, 176, 88, 255))
    return layer


def main():
    size = 1024
    icon = sky(size).convert("RGBA")
    icon.alpha_composite(moon(size))
    icon.alpha_composite(blade(size))
    folder = os.path.join(ASSETS, "AppIcon.appiconset")
    os.makedirs(folder, exist_ok=True)
    icon.convert("RGB").save(os.path.join(folder, "icon-1024.png"))
    contents = {
        "images": [{"filename": "icon-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
        "info": {"author": "xcode", "version": 1},
    }
    with open(os.path.join(folder, "Contents.json"), "w") as f:
        json.dump(contents, f, indent=2)
        f.write("\n")


if __name__ == "__main__":
    main()
