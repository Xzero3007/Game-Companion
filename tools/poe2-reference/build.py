#!/usr/bin/env python3
"""Builds the PoE 2 Reference window's and the Roadmap's data
(data/poe2/reference.json):

    curl -o /tmp/Notable.html https://poe2db.tw/us/Notable
    tools/pob2/fetch.sh                     # target/pob2: PoB's own data
    python3 tools/poe2-reference/build.py /tmp/Notable.html "<label>"

- `notables`: each passive an amulet can be instilled with, its lines and the
  three liquid emotions in the order they go in (poe2db.tw's Notable page).
- `zones`: the campaign's areas by the id the game's log names, in the order
  they are played, with their level (Path of Building's WorldAreas.lua, MIT).
- `tasks`: what the campaign gives for good, by area (poe2db.tw's quest and
  act pages, Path of Building's QuestRewards.lua), written down here by hand.

The game data is (c) Grinding Gear Games; both sources are credited in the
windows. Run it again when a new league changes them.
"""
import html
import json
import os
import re
import sys

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")

EMOTIONS = ["Diluted Liquid Ire", "Diluted Liquid Guilt", "Diluted Liquid Greed", "Liquid Paranoia", "Liquid Envy",
            "Liquid Disgust", "Liquid Despair", "Concentrated Liquid Fear", "Concentrated Liquid Suffering",
            "Concentrated Liquid Isolation", "Potent Liquid Melancholy", "Potent Liquid Ferocity", "Potent Liquid Contempt"]

# The areas in the order they are played; side areas stand beside the area
# they open from. "?" in front: optional (a task may still make it worth it).
ROUTE = {
    1: "G1_1 G1_2 ?G1_3 G1_4 G1_5 G1_6 G1_7 G1_8 G1_9 G1_11 ?G1_12 G1_13_1 G1_13_2 G1_14 G1_15",
    2: "G2_1 G2_10_1 G2_10_2 G2_2 G2_3 G2_4_1 G2_4_2 G2_4_3 G2_5_1 G2_5_2 G2_6 G2_7 ?G2_13 G2_8 G2_9_1 G2_9_2 G2_12",
    3: "G3_1 G3_3 ?G3_4 G3_2_1 ?G3_5 G3_6_1 G3_6_2 ?G3_10_Airlock G3_2_2 ?G3_7 G3_8 G3_9 G3_11 G3_12 G3_14 G3_16 G3_17",
    4: "G4_1_1 G4_1_2 G4_2_1 G4_2_2 ?G4_3_1 G4_3_2 ?G4_4_1 G4_4_2 ?G4_4_3 G4_5_1 ?G4_5_2 G4_7 G4_8a G4_10 ?G4_13 G4_11_1a G4_11_2",
    5: "G5_1 G5_2 ?G5_3_1 G5_5 ?G5_6 G5_7 G5_8_1 G5_9 G5_10 ?G5_8_2 G5_11 G5_12 ?G5_4 G5_13 G5_14 G5_15 G5_16",
    6: "G6_1 G6_2 G6_3 G6_4 G6_5 G6_6_1 G6_6_2",
}
TOWNS = {1: "G1_town", 2: "G2_town", 3: "G3_town", 4: "G4_town", 5: "G5_town", 6: "G6_town"}

POINTS = "+2 Weapon Set Passive Skill Points"
# (area, what to do, what it gives for good, a short word for the area's row)
TASKS = [
    ("G1_2", "Kill Beira of the Rotten Pack and use the head she drops", "+10% to Cold Resistance", "+10% cold"),
    ("G1_11", "Kill The Crowbell", POINTS, "+2 points"),
    ("G1_12", "Kill The King in the Mists and use the skull he drops", "+30 to Spirit", "+30 Spirit"),
    ("G1_13_1", "Take Una's Lute from her hut and bring it to her", POINTS, "+2 points"),
    ("G1_15", "Kill Candlemass, the Living Rite", "+20 to maximum Life", "+20 life"),
    ("G2_4_1", "Kill Kabala, Constrictor Queen", POINTS, "+2 points"),
    ("G2_4_1", "Take the Kabala Clan Relic along: it belongs on the altar in the Valley of the Titans", "", "relic"),
    ("G2_5_2", "Take the Sun Clan Relic along: it belongs on the altar in the Valley of the Titans", "", "relic"),
    ("G2_6", "Lay a relic on the altar and choose", "+1 Charm Slot, or 30% increased Charm Charges gained, or 30% increased Charm Effect Duration", "choice"),
    ("G2_8", "Find the Final Letter and bring it back to the caravan", POINTS, "+2 points"),
    ("G2_9_2", "Touch the Sisters of Garukhan shrine", "+10% to Lightning Resistance", "+10% lightning"),
    ("G3_3", "Kill Mighty Silverfist", POINTS, "+2 points"),
    ("G3_4", "Find the source of the Orok poison, then choose a draught in the camp", "25% increased Stun Threshold, or 30% increased Elemental Ailment Threshold, or 25% increased Mana Regeneration Rate", "choice"),
    ("G3_6_1", "Kill Blackjaw, the Remnant and use the Flame Core", "+10% to Fire Resistance", "+10% fire"),
    ("G3_7", "Kill Ignagduk, the Bog Witch and use the skull she drops", "+30 to Spirit", "+30 Spirit"),
    ("G3_16", "Finish the Blood Sacrifice", POINTS, "+2 points"),
    ("G4_1_1", "Kill the Blind Beast", POINTS, "+2 points"),
    ("G4_3_1", "Hunt the Great White One and choose a Karui lesson", "30% increased Armour, Evasion and Energy Shield, or +15% of Armour also applies to Elemental Damage, or Deflection Rating equal to 12% of Evasion Rating, or 12% faster start of Energy Shield Recharge", "choice"),
    ("G4_4_1", "Find Navali's Rest", "5% increased maximum Mana", "+5% mana"),
    ("G4_4_2", "Pass Tawhoa's, Tasalio's and Ngamahu's tests, choose a tattoo at each", "+5 to Dexterity or +5% to Lightning Resistance; +5 to Intelligence or +5% to Cold Resistance; +5 to Strength or +5% to Fire Resistance", "3 tattoos"),
    ("G4_4_3", "Win the Trial of the Ancestors against Yama the White", POINTS, "+2 points"),
    ("G4_5_2", "Find the Goddess of Justice and choose", "30% increased Life Recovery from Flasks, or 30% increased Mana Recovery from Flasks", "choice"),
    ("G5_3_1", "Clear the blockage and take the Mysterious Vial", "5% increased maximum Life", "+5% life"),
    ("G5_6", "Kill Thrax, Cyclops of Trarthus, and bring Veronica to Cedrus", POINTS, "+2 points"),
    ("G5_8_2", "Find the Gemcrust Skull", "+40 to Spirit", "+40 Spirit"),
    ("G6_5", "Kill Oriana and use the book she drops", POINTS, "+2 points"),
    ("G6_6_2", "Kill the Beast and use the book it drops", POINTS, "+2 points"),
]


def text(s):
    s = re.sub(r"<[^>]+>", "", s)
    return re.sub(r"\s+", " ", html.unescape(s)).replace(" %", "%").replace(" ,", ",").replace(" .", ".").strip()


def notables(page):
    """Each entry: name, the emotions, then its lines."""
    full = {e.split()[-1]: e for e in EMOTIONS}
    page = re.sub(r"<(script|style)\b.*?</\1>", "", page, flags=re.S)
    page = re.sub(r"\s*\n\s*", " ", page)
    page = re.sub(r"<img[^>]*>", "\x01", page)
    page = re.sub(r"<br\s*/?>|</div>|</li>|</p>", "\n", page)
    lines = [text(x) for x in page.split("\n")]
    lines = [x.replace("\x01", "").strip() if x.replace("\x01", "").strip() else ("\x01" if "\x01" in x else "") for x in lines]
    lines = [x for x in lines if x]
    out = []
    for i, line in enumerate(lines):
        m = re.match(r"^Liquid Emotions ?: ?(.+)$", line)
        if not m:
            continue
        names = [x.strip() for x in m[1].split(",")]
        if len(names) != 3 or any(n not in full for n in names):
            sys.exit("unknown emotions: " + line)
        stats = []
        for x in lines[i + 1:]:
            if x == "\x01" or x.startswith("Liquid Emotions"):
                break
            # A line broken on the page goes on in small letters.
            if stats and x[:1].islower():
                stats[-1] += " " + x
            else:
                stats.append(x)
        # The next entry's name stands at the end when its picture had no line of its own.
        out.append({"n": lines[i - 1], "e": [EMOTIONS.index(full[n]) for n in names], "x": stats})
    for a, b in zip(out, out[1:]):
        if a["x"] and a["x"][-1] == b["n"]:
            a["x"].pop()
    seen, once = set(), []
    for x in out:
        k = (x["n"], tuple(x["e"]))
        if k not in seen:
            seen.add(k)
            once.append(x)
    return once


def zones():
    source = open(os.path.join(ROOT, "target/pob2/src/Data/WorldAreas.lua"), encoding="utf-8").read()
    areas = {}
    for m in re.finditer(r'worldAreas\["([^"]+)"\] = \{(.*?)\n\}', source, re.S):
        areas[m[1]] = (re.search(r'baseName = "([^"]*)"', m[2])[1], int(re.search(r"level = (\d+)", m[2])[1]))
    out = []
    for act, route in ROUTE.items():
        for z in route.split():
            side = z.startswith("?")
            z = z.lstrip("?")
            name, level = areas[z]
            out.append({"id": z, "n": name, "l": level, "a": act, **({"side": True} if side else {})})
        out.append({"id": TOWNS[act], "n": areas[TOWNS[act]][0], "l": 0, "a": act, "town": True})
    return out


def main():
    page = open(sys.argv[1], encoding="utf-8").read()
    z = zones()
    ids = {x["id"] for x in z}
    tasks = [{"id": "", "z": a, "do": b, "gives": c, "word": d} for a, b, c, d in TASKS]
    count = {}
    for t in tasks:
        assert t["z"] in ids, t
        k = count[t["z"]] = count.get(t["z"], 0) + 1
        t["id"] = t["z"] + ":" + str(k)
    n = notables(page)
    data = {"source": sys.argv[2], "emotions": EMOTIONS, "notables": n, "zones": z, "tasks": tasks}
    path = os.path.join(ROOT, "data/poe2/reference.json")
    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
        f.write("\n")
    print(len(n), "notables,", len(z), "zones,", len(tasks), "tasks,", os.path.getsize(path), "bytes")


main()
