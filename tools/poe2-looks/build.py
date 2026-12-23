#!/usr/bin/env python3
"""Builds data/poe2/looks.json: which part of which of Path of Building's
class pictures belongs to an ascendancy, and the two colours the PoE 2 windows
take on with it (the "class look").

    python3 -I tools/poe2-looks/build.py <folder with background-*.webp>

Reads target/pob2 (tools/pob2/fetch.sh). The pictures are only read for their
colours: the app fetches each class's picture once from Path of Building's
GitHub when it is first shown (src/poe2_files.rs). Needs Pillow.
"""
import colorsys, json, re, sys
from pathlib import Path

from PIL import Image

root = Path(__file__).resolve().parents[2]
art = Path(sys.argv[1])
tree = (root / "target/pob2/src/TreeData/1_0/tree.lua").read_text()
commit = (root / "target/pob2/VERSION").read_text().split()[-1]

# Hues chosen by eye where the picture's strongest one says little (degrees).
BY_HAND = {"Blood Mage": 350, "Lich": 235, "Deadeye": 215, "Amazon": 140, "Ritualist": 265, "Knight": 42, "Tactician": 45}
# The ones shown on the design canvas (MN, 2026-12-23).
APPROVED = {"Stormweaver": ("#c3a5ff", "#dccbff"), "Infernalist": ("#ff8f66", "#ffb899"), "Abyssal Lich": ("#a6d65c", "#c6e892")}


def colour(tile):
    """The hue the picture glows in: the pixels' hues, weighted by how
    bright and how coloured they are."""
    small = tile.convert("RGB").resize((96, 96))
    bins = [0.0] * 36
    for r, g, b in zip(*[iter(small.tobytes())] * 3):
        h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
        bins[int(h * 36) % 36] += (s * v) ** 2
    best = max(range(36), key=lambda i: bins[i - 1] + 2 * bins[i] + bins[(i + 1) % 36])
    return best * 10 + 5


def shades(hue):
    """An accent that reads on the dark ground, and its lighter partner."""
    def one(light, sat):
        r, g, b = colorsys.hls_to_rgb(hue / 360, light, sat)
        return "#%02x%02x%02x" % (round(r * 255), round(g * 255), round(b * 255))
    return one(0.68, 0.85), one(0.82, 0.85)


coords = {}
for file, block in re.findall(r'\["background-(\w+)\.webp"\]=\{(.*?)\n\t\t\}', tree, re.S):
    for name, h, w, x, y in re.findall(r'\["(\w+:Class\d)"\]=\{\s*h=(\d+),\s*w=(\d+),\s*x=(\d+),\s*y=(\d+)', block):
        coords[name] = (file, int(x), int(y), int(w), int(h))
out = {}
for image, name in re.findall(r'image="(class\w+:Class[1-9])".*?\bname="([^"]+)"', tree, re.S):
    if image not in coords or name in out:
        continue
    file, x, y, w, h = coords[image]
    tile = Image.open(art / f"background-{file}.webp").crop((x, y, x + w, y + h))
    accent, light = APPROVED.get(name) or shades(BY_HAND.get(name, colour(tile)))
    out[name] = {"file": file, "x": x, "y": y, "w": w, "h": h, "accent": accent, "light": light}
(root / "data/poe2/looks.json").write_text(json.dumps({"source": "Path of Building Community (PoE 2)", "commit": commit, "looks": out}, separators=(",", ":")) + "\n")
print(len(out), {k: v["accent"] for k, v in out.items()})
