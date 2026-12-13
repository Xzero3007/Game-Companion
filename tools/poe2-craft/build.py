#!/usr/bin/env python3
"""Builds the PoE 2 crafting helper's data (data/poe2/craft.json) from a
Path of Building Community (PoE 2) checkout:

    python3 tools/poe2-craft/build.py <PathOfBuilding-PoE2 checkout> [label]

Reads src/Data/ModItem.lua (every item mod: prefix or suffix, affix name,
lines with their ranges, the item level of its tier, its group, its spawn
weights per base tag, its tags) and src/Data/Bases/*.lua (each base's class
and tags). Path of Building is MIT licensed; the item data is (c) Grinding
Gear Games. Only mods that can roll on some base are kept, and the mods
the essences give (src/Data/Essence.lua: each essence's mod per item class),
and the Abyssal Lords' mods that only desecration gives (src/Data/ModVeiled.lua:
the mods tagged ulaman_mod, amanamu_mod or kurgal_mod). The weights in
PoB's PoE 2 data are 0 or 1 only (GGG does not publish the real ones), so
they only say whether a mod can roll on a base.

Run it again when Path of Building brings a new league's data.
"""
import json
import os
import re
import sys

MOD = re.compile(
    r'^\s*\["(?P<id>[^"]+)"\] = \{ type = "(?P<type>Prefix|Suffix)", affix = "(?P<affix>(?:[^"\\]|\\.)*)", '
    r'(?P<lines>.*?), statOrder = .*?level = (?P<level>\d+), group = "(?P<group>[^"]+)", '
    r'weightKey = \{ (?P<wk>.*?) \}, weightVal = \{ (?P<wv>.*?) \}(?:, weightMultiplierKey = \{.*?\}, weightMultiplierVal = \{.*?\})?, '
    r'modTags = \{ (?P<tags>.*?) \}'
)
STRING = re.compile(r'"((?:[^"\\]|\\.)*)"')
BASE = re.compile(r'itemBases\["[^"]+"\] = \{\s*name = "(?P<name>(?:[^"\\]|\\.)*)",\s*type = "(?P<type>[^"]*)",(?:\s*subType = "(?P<sub>[^"]*)",)?(?P<body>.*?)\n\}', re.S)
TAGS = re.compile(r'tags = \{ (.*?) \}')


def unquote(s):
    return s.replace('\\"', '"').replace("\\\\", "\\")


ESSENCE = re.compile(r'name = "(?P<name>[^"]+)", type = "(?P<type>[^"]+)", tierLevel = (?P<level>\d+), mods = \{(?P<mods>.*?)\}, \}')
# Essences that work on a Rare item (they remove a random mod, then add
# theirs); the others make a Magic item Rare with their mod.
ON_RARE = ("Hysteria", "Delirium", "Horror", "Insanity", "Abyss", "Breach")


def essences(path):
    out = []
    for line in open(path, encoding="utf-8"):
        m = ESSENCE.search(line)
        if not m:
            continue
        per_class = dict(re.findall(r'\["([^"]+)"\] = "([^"]+)"', m["mods"]))
        rare = m["name"].startswith("Perfect ") or m["type"] in ON_RARE
        out.append({"n": m["name"], "r": 1 if rare else 0, "m": per_class})
    return out


def mods(path, also=()):
    out = []
    extra = {}
    unread = 0
    for line in open(path, encoding="utf-8"):
        if not line.lstrip().startswith('["'):
            continue
        m = MOD.match(line)
        if not m:
            unread += 1
            continue
        keys = [unquote(k) for k in STRING.findall(m["wk"])]
        vals = [int(v) for v in re.findall(r"-?\d+", m["wv"])]
        rolls = len(keys) == len(vals) and any(v > 0 for v in vals)
        if not rolls:
            # Not in any pool, but an essence gives it.
            if m["id"] in also:
                extra[m["id"]] = {
                    "t": "p" if m["type"] == "Prefix" else "s",
                    "g": m["group"],
                    "l": int(m["level"]),
                    "x": [unquote(s) for s in STRING.findall(m["lines"])],
                    "k": [unquote(s) for s in STRING.findall(m["tags"])],
                }
            continue
        out.append({
            "id": m["id"],
            "t": "p" if m["type"] == "Prefix" else "s",
            "a": unquote(m["affix"]),
            "g": m["group"],
            "l": int(m["level"]),
            "x": [unquote(s) for s in STRING.findall(m["lines"])],
            # The weights in PoB's order: the first key a base has decides.
            "w": [[k, v] for k, v in zip(keys, vals)],
            "k": [unquote(s) for s in STRING.findall(m["tags"])],
        })
    return out, extra, unread


LORDS = {"ulaman_mod": "Ulaman", "amanamu_mod": "Amanamu", "kurgal_mod": "Kurgal"}


def desecrated(path):
    """The Abyssal Lords' mods: only desecration (a bone, then the Well of
    Souls) gives them. `d` names the lord."""
    out = []
    for line in open(path, encoding="utf-8"):
        if not line.lstrip().startswith('["'):
            continue
        m = MOD.match(line)
        if not m:
            continue
        tags = [unquote(s) for s in STRING.findall(m["tags"])]
        lord = next((LORDS[t] for t in tags if t in LORDS), "")
        if not lord:
            continue
        keys = [unquote(k) for k in STRING.findall(m["wk"])]
        vals = [int(v) for v in re.findall(r"-?\d+", m["wv"])]
        if len(keys) != len(vals) or not any(v > 0 for v in vals):
            continue
        out.append({
            "id": m["id"],
            "t": "p" if m["type"] == "Prefix" else "s",
            "a": unquote(m["affix"]),
            "g": m["group"],
            "l": int(m["level"]),
            "x": [unquote(s) for s in STRING.findall(m["lines"])],
            "w": [[k, v] for k, v in zip(keys, vals)],
            "k": [t for t in tags if t not in LORDS and t != "unveiled_mod"],
            "d": lord,
        })
    return out


def bases(folder):
    out = {}
    for name in sorted(os.listdir(folder)):
        if not name.endswith(".lua"):
            continue
        text = open(os.path.join(folder, name), encoding="utf-8").read()
        for b in BASE.finditer(text):
            tags = TAGS.search(b["body"])
            if not tags:
                continue
            keys = re.findall(r"([A-Za-z0-9_]+) = true", tags.group(1))
            base = unquote(b["name"])
            if base in out:
                continue
            out[base] = [b["type"], b["sub"] or "", keys]
    return out


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    root = sys.argv[1]
    label = sys.argv[2] if len(sys.argv) > 2 else "Path of Building Community (PoE 2)"
    all_essences = essences(os.path.join(root, "src/Data/Essence.lua"))
    wanted = {i for e in all_essences for i in e["m"].values()}
    all_mods, essence_mods, unread = mods(os.path.join(root, "src/Data/ModItem.lua"), wanted)
    known = {m["id"] for m in all_mods} | set(essence_mods)
    # Essence mods that Path of Building lists without a side (a few
    # "display" mods) are left out.
    for e in all_essences:
        e["m"] = {c: i for c, i in e["m"].items() if i in known}
    all_essences = [e for e in all_essences if e["m"]]
    if unread:
        sys.exit(f"{unread} mods could not be read: the file's format changed")
    all_bases = bases(os.path.join(root, "src/Data/Bases"))
    lord_mods = desecrated(os.path.join(root, "src/Data/ModVeiled.lua"))
    if not lord_mods:
        sys.exit("no Abyssal Lord mods read from ModVeiled.lua: the file's format changed")
    # Bases on which some mod can roll (no quest items or coins).
    def rolls(tags):
        for m in all_mods:
            for k, v in m["w"]:
                if k in tags:
                    if v > 0:
                        return True
                    break
        return False
    kept = {n: b for n, b in all_bases.items() if rolls(set(b[2]))}
    data = {
        "source": label + ", MIT licence; item data (c) Grinding Gear Games",
        "bases": kept,
        "mods": all_mods,
        "essences": all_essences,
        "essenceMods": essence_mods,
        "desecrated": lord_mods,
    }
    here = os.path.dirname(os.path.abspath(__file__))
    target = os.path.join(here, "../../data/poe2/craft.json")
    with open(target, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
        f.write("\n")
    print(f"craft.json: {len(kept)} bases, {len(all_mods)} mods, {len(all_essences)} essences (+{len(essence_mods)} mods), {len(lord_mods)} lord mods, {os.path.getsize(target) // 1024} KiB")


if __name__ == "__main__":
    main()
