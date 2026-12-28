"""Finds the dungeon of quests that build_db.py's own look at their zone and objectives has none for. Part of
tools/build_db.py; run by itself, it puts them in Data/Quests.lua (`inst`):

  python3 tools/dungeons.py

A quest belongs to a dungeon or raid when
  - whoever gives it, or whoever takes it, is nowhere but in there;
  - the game's data calls it a dungeon quest, and its text names one dungeon and no other;
  - it is called a dungeon quest, and it is taken, by one whose place nobody knows, from who takes another quest
    of that dungeon;
  - it is called a dungeon quest, and all the others of its zone, three or more, are of one dungeon.
"""
import collections
import os
import re

import breadcrumbs

FL_DUNGEON, FL_UNAVAILABLE = 1, 128
OTHERS = 3
HERE = os.path.dirname(os.path.abspath(__file__))


def link(quests, names, inside):
    """Adds the dungeons found to `quests`. names: { dungeon: its name }. inside(kind, id): the dungeon an "npc" or
    "obj" is in when it is nowhere else, 0 when it is anywhere else, None when no place of it is known. Returns what
    it did, as lines."""
    done = []

    def only(kind, who):
        """The dungeon all of these are in."""
        where = {inside(kind, i) for i in who} - {None}
        return where.pop() if len(where) == 1 else 0

    def put(qid, area, why):
        quests[qid]["inst"] = area
        done.append(f"{qid} {quests[qid]['name']}: {names[area]} ({why})")

    words = {area: re.compile(r"\b" + re.escape(re.sub(r"^The ", "", name)) + r"\b") for area, name in names.items()}
    def text(r):
        return r["obj_text"] if isinstance(r["obj_text"], str) else " ".join(map(str, r["obj_text"]))

    todo = [qid for qid, r in sorted(quests.items()) if not r["inst"] and not r["flags"] & FL_UNAVAILABLE]
    for qid in todo:
        r = quests[qid]
        both = r["st_npc"] and r["st_obj"]  # then the object has what the quest asks for, or starts it elsewhere
        area = not both and (only("npc", r["st_npc"]) or only("obj", r["st_obj"])) or only("npc", r["en_npc"]) or only("obj", r["en_obj"])
        if area:
            put(qid, area, "given or handed in there")
        elif r["flags"] & FL_DUNGEON:
            named = [a for a, w in words.items() if w.search(text(r))]
            if len(named) == 1:
                put(qid, named[0], "its text")
    todo = [qid for qid in todo if quests[qid]["flags"] & FL_DUNGEON and not quests[qid]["inst"]]
    for qid in todo:
        r = quests[qid]
        if r["st_npc"] and all(inside("npc", n) is None for n in r["st_npc"]):
            areas = {quests[p]["inst"] for p in r["pre_all"] + r["pre_any"] if p in quests and set(quests[p]["en_npc"]) & set(r["st_npc"])}
            if len(areas) == 1 and areas != {0}:
                put(qid, areas.pop(), "with the quest before it")
    zones = collections.defaultdict(collections.Counter)
    for r in quests.values():
        if r["flags"] & FL_DUNGEON and not r["flags"] & FL_UNAVAILABLE and r["zone"] > 0 and r["inst"]:
            zones[r["zone"]][r["inst"]] += 1
    for qid in todo:
        found = zones.get(quests[qid]["zone"], {})
        if not quests[qid]["inst"] and len(found) == 1 and sum(found.values()) >= OTHERS:
            put(qid, next(iter(found)), "as the others of its zone")
    return done


def spawns(table, field):
    """{ id: the areas it is in } of Data/Npcs.lua or Data/Objects.lua."""
    out = {}
    for line in open(os.path.join(HERE, "..", "Data", table), encoding="utf-8"):
        m = re.fullmatch(r"\[(\d+)\]=\{(.*)\},", line.rstrip("\n"))
        if m:
            raw = breadcrumbs.split(m[2])
            out[int(m[1])] = [int(a) for a in re.findall(r"\[(\d+)\]=\{[-\d]", raw[field])] if len(raw) > field else []
    return out


def main():
    text = open(os.path.join(HERE, "..", "Data", "Dungeons.lua"), encoding="utf-8").read()
    names = {int(a): n for a, n in re.findall(r'^\[(\d+)\]=\{"([^"]+)"', text, re.M)}
    known = {"npc": spawns("Npcs.lua", 2), "obj": spawns("Objects.lua", 1)}

    def inside(kind, i):
        areas = known[kind].get(i)
        if not areas:
            return None
        return areas[0] if set(areas) <= {areas[0]} and areas[0] in names else 0

    done = []
    breadcrumbs.edit(numbers={"flags", "zone", "inst"}, lists={"st_npc", "st_obj", "en_npc", "en_obj", "pre_all", "pre_any"},
                     words={"obj_text"}, change=lambda quests: done.extend(link(quests, names, inside)))
    for line in done:
        print(line)


if __name__ == "__main__":
    main()
