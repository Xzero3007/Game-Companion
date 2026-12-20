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
the mods tagged ulaman_mod, amanamu_mod or kurgal_mod), the jewels' own
pool (ModJewel.lua), the Bloodmarks (ModBloodmarked.lua), the corrupted
enchants (ModCorrupted.lua) and the socketables (ModRunes.lua). Each mod's
`h` holds the trade site's stat numbers (PoB's tradeHashes). The weights in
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
    r'(?:, tradeHashes = \{ (?P<hashes>.*?)\} \},?)?'
)
# A corrupted enchant (a Vaal Orb's outcome): no side, no affix name.
CORRUPTED = re.compile(
    r'^\s*\["(?P<id>[^"]+)"\] = \{ type = "Corrupted", affix = "", (?P<lines>.*?), statOrder = .*?level = (?P<level>\d+), group = "(?P<group>[^"]+)", '
    r'weightKey = \{ (?P<wk>.*?) \}, weightVal = \{ (?P<wv>.*?) \}, modTags = \{ (?P<tags>.*?) \}'
    r'(?:, tradeHashes = \{ (?P<hashes>.*?)\} \},?)?'
)
HASH = re.compile(r'\[(\d+)\] = \{ "[^"]')


def hashes(text):
    """The trade site's stat numbers of a mod (`explicit.stat_<n>` there),
    those with a line of their own."""
    return [int(n) for n in HASH.findall(text or "")]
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
                    "h": hashes(m["hashes"]),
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
            "h": hashes(m["hashes"]),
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
            "h": hashes(m["hashes"]),
        })
    return out


FACTIONS = {"conquerors_karui_mod": "Karui", "conquerors_ezomyte_mod": "Ezomyte", "conquerors_maraketh_mod": "Maraketh", "conquerors_vampire_mod": "Sanguar"}


def bloodmarked(path):
    """The Bloodmarks (league Conquerors of Wraeclast): suffixes "of Blood"
    that only a Bloodvial gives, in place of a suffix. `f` names the faction."""
    out = []
    unread = 0
    for line in open(path, encoding="utf-8"):
        if not line.lstrip().startswith('["'):
            continue
        m = MOD.match(line)
        if not m:
            unread += 1
            continue
        tags = [unquote(s) for s in STRING.findall(m["tags"])]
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
            "k": [t for t in tags if t not in FACTIONS],
            "f": next((FACTIONS[t] for t in tags if t in FACTIONS), ""),
            "h": hashes(m["hashes"]),
        })
    return out, unread


def corrupted(path):
    """The enchants a Vaal Orb can give, per base tag."""
    out = []
    for line in open(path, encoding="utf-8"):
        m = CORRUPTED.match(line)
        if not m:
            continue
        keys = [unquote(k) for k in STRING.findall(m["wk"])]
        vals = [int(v) for v in re.findall(r"-?\d+", m["wv"])]
        if len(keys) != len(vals) or not any(v > 0 for v in vals):
            continue
        out.append({
            "id": m["id"],
            "g": m["group"],
            "l": int(m["level"]),
            "x": [unquote(s) for s in STRING.findall(m["lines"])],
            "w": [[k, v] for k, v in zip(keys, vals)],
            "h": hashes(m["hashes"]),
        })
    return out


SOCKETABLE = re.compile(r'^\t\["((?:[^"\\]|\\.)*)"\] = \{$')
SLOT = re.compile(r'^\t\t\["([^"]+)"\] = \{$')


def socketables(path):
    """Runes, soul cores and talismans: what each gives per kind of item
    it goes into. `n` name, `y` kind, `s` slot -> { x lines, h, limit `m`,
    `b` 1 when it stays in its socket for good }."""
    out = []
    cur = None
    slot = None
    for line in open(path, encoding="utf-8"):
        line = line.rstrip("\n")
        m = SOCKETABLE.match(line)
        if m:
            cur = {"n": unquote(m.group(1)), "y": "", "s": {}}
            out.append(cur)
            slot = None
            continue
        m = SLOT.match(line)
        if m and cur is not None:
            slot = {"x": [], "h": []}
            cur["s"][m.group(1)] = slot
            continue
        if slot is None:
            continue
        text = line.strip()
        if text.startswith("type = "):
            cur["y"] = STRING.search(text).group(1)
        elif text.startswith("limit = "):
            slot["m"] = int(re.search(r"\d+", text).group(0))
        elif text.startswith("isSocketBound = true"):
            slot["b"] = 1
        elif text.startswith("tradeHashes"):
            slot["h"] = hashes(text)
        elif text.startswith('"') and line.startswith("\t\t\t\t\""):
            slot["x"].append(unquote(STRING.match(text).group(1)))
        elif text in ("},", "}") and line.startswith("\t\t}"):
            slot = None
    return [s for s in out if s["s"]]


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
    # Jewels have a pool of their own (ModJewel.lua), by the jewel's tags.
    jewel_mods, _, jewel_unread = mods(os.path.join(root, "src/Data/ModJewel.lua"))
    all_mods += jewel_mods
    unread += jewel_unread
    blood, blood_unread = bloodmarked(os.path.join(root, "src/Data/ModBloodmarked.lua"))
    unread += blood_unread
    vaal = corrupted(os.path.join(root, "src/Data/ModCorrupted.lua"))
    sockets = socketables(os.path.join(root, "src/Data/ModRunes.lua"))
    if not jewel_mods or not blood or not vaal or not sockets:
        sys.exit(f"jewel mods {len(jewel_mods)}, bloodmarks {len(blood)}, corrupted {len(vaal)}, socketables {len(sockets)}: a file's format changed")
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
        "blood": blood,
        "corrupted": vaal,
        "sockets": sockets,
    }
    here = os.path.dirname(os.path.abspath(__file__))
    target = os.path.join(here, "../../data/poe2/craft.json")
    with open(target, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
        f.write("\n")
    print(f"craft.json: {len(kept)} bases, {len(all_mods)} mods, {len(all_essences)} essences (+{len(essence_mods)} mods), {len(lord_mods)} lord mods, {len(blood)} bloodmarks, {len(vaal)} corrupted, {len(sockets)} socketables, {os.path.getsize(target) // 1024} KiB")


if __name__ == "__main__":
    main()
