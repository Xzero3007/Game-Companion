#!/usr/bin/env python3
"""Builds the PoE 2 waystone checker's data (data/poe2/waystones.json) from
poe2db.tw's waystone page:

    curl -o /tmp/waystones.html https://poe2db.tw/us/Waystones
    python3 tools/poe2-waystones/build.py /tmp/waystones.html "<label>"

Reads the tables "Waystones Mods" (the mods a waystone rolls, prefix or
suffix, with each tier's lines) and "Desecrated Waystone Mods" (the abyssal
ones). The lines a waystone shows come first; the bonus they give (pack
size, rarity, more waystones) is kept as `bonus`, since the game does not
show it on the mod but adds it to the waystone's own values. Tiers whose
lines read the same once numbers are taken out are one mod. The game data
is (c) Grinding Gear Games; poe2db.tw is credited in the window.

Run it again when a new league changes the waystones.
"""
import html
import json
import os
import re
import sys

# The lines the game does not show on the mod (poe2db adds them in grey
# after the shown lines): what the mod adds to the waystone's values.
BONUS = re.compile(r"^\d+% more (Pack size|Rarity of Items found in this Area|Waystones found in Area|Magic and Rare Monsters)$"
                   r"|^Monsters have \d+% more Effectiveness$|^Rare Monsters have \d+% more chance of Monster Modifiers$")


def rows(segment):
    out = []
    for r in re.findall(r"<tr>(.*?)</tr>", segment, re.S):
        tds = re.findall(r"<td>(.*?)</td>", r, re.S)
        if len(tds) != 3:
            continue
        d = re.sub(r'<span class="secondary">.*?</span>', "", tds[2], flags=re.S)
        d = d.replace('<span class="ndash">—</span>', "-")
        lines = [html.unescape(re.sub(r"<[^>]+>", "", x)).strip() for x in re.split(r"<br\s*/?>", d)]
        lines = [re.sub(r"\s+", " ", l) for l in lines if l]
        if lines:
            out.append({"name": html.unescape(tds[0].strip()), "side": tds[1].strip().lower(), "lines": lines})
    return out


def shape(line):
    return re.sub(r"\(-?\d+--?\d+\)|-?\d+", "#", line)


def section(page, title, end_titles):
    # The first mention is the tab list at the top; the table follows the last one.
    start = page.rfind(">" + title)
    if start < 0:
        sys.exit("no table '%s' on the page" % title)
    end = len(page)
    for t in end_titles:
        i = page.find(">" + t, start + 1)
        if 0 < i < end:
            end = i
    return page[start:end]


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    page = open(sys.argv[1], encoding="utf-8").read()
    label = sys.argv[2] if len(sys.argv) > 2 else ""
    heads = ["Waystones Mods", "Level Resist Penalty", "Map Content", "Desecrated Waystone Mods"]
    tables = [("map", section(page, "Waystones Mods", heads[1:])), ("abyss", section(page, "Desecrated Waystone Mods", heads[:1]))]
    mods = []
    by_key = {}
    for kind, seg in tables:
        for r in rows(seg):
            shown = [l for l in r["lines"] if not BONUS.match(l)]
            bonus = [l for l in r["lines"] if BONUS.match(l)]
            # A line poe2db splits in two ("... for 10 seconds" / "after killing ...").
            joined = []
            for l in shown:
                if joined and l[:1].islower():
                    joined[-1] += " " + l
                else:
                    joined.append(l)
            shown = joined
            if not shown:
                continue
            key = r["side"][0] + ":" + " / ".join(shape(l) for l in shown)
            if key not in by_key:
                by_key[key] = {"id": "w%d" % len(mods), "kind": kind, "side": r["side"], "lines": [shape(l) for l in shown],
                               "tiers": [], "bonus": [shape(b).replace("#", "{}") for b in bonus]}
                if kind == "abyss":
                    by_key[key]["name"] = r["name"]
                mods.append(by_key[key])
            m = by_key[key]
            tier = {"lines": shown, "bonus": bonus}
            if tier not in m["tiers"]:
                m["tiers"].append(tier)
    for m in mods:
        # The bonus shape is kept per mod; each tier's own numbers stay in its lines.
        m["bonus"] = m["tiers"][0]["bonus"] if m["tiers"] else []
        for t in m["tiers"]:
            del t["bonus"]
    out = {"label": label, "source": "poe2db.tw/us/Waystones", "mods": mods}
    path = os.path.join(os.path.dirname(__file__), "..", "..", "data", "poe2", "waystones.json")
    with open(path, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
        f.write("\n")
    print("%d mods (%d map, %d abyss) -> %s" % (len(mods), sum(m["kind"] == "map" for m in mods), sum(m["kind"] == "abyss" for m in mods), os.path.normpath(path)))


if __name__ == "__main__":
    main()
