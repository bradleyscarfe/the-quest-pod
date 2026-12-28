"""Finds the breadcrumbs that QuestieDB doesn't have down as one: quests that lead on to another which the
game also gives without them. Part of tools/build_db.py; run by itself, it puts them in Data/Quests.lua:

  python3 tools/breadcrumbs.py

Two kinds, by what the data says about the quest it leads to:
  - it doesn't need the breadcrumb (a breadcrumb of AllTheThings, or QuestieDB's next quest in the chain):
    taking it closes the breadcrumb, so it goes in `bc_for`, or in `excl` when that has another quest.
  - it needs one of several quests, and this is one of them (QuestieDB's next quest in the chain): both can
    be done, so it goes in `first`: to be done before those quests, though they don't close it.
A breadcrumb without a known giver gets that of its other version, when it has one: the same quest for the
same characters, under another number. Only one of the two is given, so they close each other. So do two
breadcrumbs to one quest that are the same in all of that and ask for the same things.
"""
import os
import re

FL_REPEATABLE, FL_UNAVAILABLE, FL_BREADCRUMB = 64, 128, 512
ALLIANCE, HORDE = 1 << 32 | 77, 1 << 33 | 178
HERE = os.path.dirname(os.path.abspath(__file__))
NEXT = os.path.join(HERE, "data", "breadcrumbs.txt")


def before(quests, qid, strict, seen=None):
    """The quests that come before one. `strict`: only those it can't be taken without."""
    seen = set() if seen is None else seen
    r = quests.get(qid)
    if r:
        for p in r["pre_all"] + (r["pre_any"] if not strict or len(r["pre_any"]) == 1 else []):
            if p not in seen:
                seen.add(p)
                before(quests, p, strict, seen)
    return seen


def link(quests, att_next):
    """Adds the breadcrumbs found to `quests`. Returns what it did: { what: [lines] }."""
    found = {}
    for b, targets in att_next.items():
        for t in targets:
            found[b, t] = "closed"
    for b, r in quests.items():
        t = r["nxt"]
        if t in quests and (b, t) not in found:
            found[b, t] = "first" if b in quests[t]["pre_any"] else "closed"
    done = {"closed": [], "first": [], "giver": [], "versions": []}
    for (b, t), kind in sorted(found.items()):
        if b == t or b not in quests or t not in quests:
            continue
        x, y = quests[b], quests[t]
        if x["flags"] & (FL_UNAVAILABLE | FL_REPEATABLE) or y["flags"] & FL_UNAVAILABLE:
            continue
        if {x["side"], y["side"]} == {1, 2}:
            continue
        if t in [x["bc_for"]] + x["excl"] + x["lock_by"] + x["first"]:
            continue  # known already
        if b in before(quests, t, True) or t in before(quests, b, False):
            continue  # a quest it needs, or one that comes after it
        if kind == "first":
            x["first"] = x["first"] + [t]
        elif x["bc_for"]:
            x["excl"] = sorted(x["excl"] + [t])
        else:
            x["bc_for"] = t
        x["flags"] |= FL_BREADCRUMB
        done[kind].append(f"{b} {x['name']}: {t} {y['name']}")
    races = {1: ALLIANCE, 2: HORDE}

    def same(x, r):
        """Whether two quests are versions of one: the same name, characters, quests before them and things to bring."""
        return (all(r[f] == x[f] for f in ("name", "classes", "pre_all", "pre_any", "obj_item"))
                and (r["races"] or races.get(r["side"], 0)) == (x["races"] or races.get(x["side"], 0)))

    def close(a, b):
        x, y = quests[a], quests[b]
        x["excl"], y["excl"] = sorted({*x["excl"], b}), sorted({*y["excl"], a})

    leads = lambda x: {x["bc_for"], *x["first"]} - {0}
    crumbs = {b for b, r in quests.items() if r["flags"] & FL_BREADCRUMB and not r["flags"] & (FL_UNAVAILABLE | FL_REPEATABLE)}
    for b in sorted(crumbs):
        for c in sorted(crumbs):
            x, y = quests[b], quests[c]
            if (c > b and x["name"] == y["name"] and x["obj_item"] and same(x, y) and leads(x) & leads(y)
                    and not (c in x["excl"] and b in y["excl"])):
                close(b, c)
                done["versions"].append(f"{b} {x['name']}: {c}")
    for b in sorted(crumbs):
        x = quests[b]
        if x["st_npc"] or x["st_obj"] or x["st_item"]:
            continue
        twins = [q for q, r in quests.items() if r["st_npc"] and not r["flags"] & FL_UNAVAILABLE and same(x, r)]
        if len(twins) == 1:
            x["st_npc"] = list(quests[twins[0]]["st_npc"])
            close(b, twins[0])
            done["giver"].append(f"{b} {x['name']}: {x['st_npc']}, as {twins[0]}")
    return done


def read_next(path=NEXT):
    out = {}
    for line in open(path, encoding="utf-8"):
        if not line.startswith("#"):
            b, targets = line.split(":")
            out[int(b)] = [int(t) for t in targets.split()]
    return out


def write_next(att_next, path=NEXT):
    with open(path, "w", encoding="utf-8") as f:
        f.write("# AllTheThings (MIT), Forever: its breadcrumbs, each with the quests it leads to. Written by tools/build_db.py.\n")
        for b in sorted(att_next):
            f.write(f"{b}: {' '.join(map(str, att_next[b]))}\n")


# ---------------------------------------------------------------- by itself: Data/Quests.lua as it is
def split(row):
    """The fields of a quest's row, as they are written."""
    out, at, depth = [], 0, 0
    for m in re.finditer(r'"(?:[^"\\]|\\.)*"|[{},]', row):
        c = m[0]
        if c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
        elif c == "," and depth == 0:
            out.append(row[at:m.start()])
            at = m.end()
    return out + [row[at:]]


def edit(numbers, lists, change, words=frozenset()):
    """Lets change(quests) work on these fields of the quests in Data/Quests.lua, and writes what is different."""
    path = os.path.join(HERE, "..", "Data", "Quests.lua")
    lines = open(path, encoding="utf-8").read().split("\n")
    head = next(i for i, l in enumerate(lines) if l.startswith("QCG.QuestFields="))
    fields = re.findall(r"(\w+)=\d+", lines[head])
    for f in sorted(numbers | lists):
        if f not in fields:
            fields.append(f)
            lines[head] = "QCG.QuestFields={" + ",".join(f"{n}={i + 1}" for i, n in enumerate(fields)) + "}"
    quests, rows = {}, {}
    for i, l in enumerate(lines):
        m = re.fullmatch(r"\[(\d+)\]=\{(.*)\},", l)
        if m:
            raw = split(m[2])
            raw += ["nil"] * (len(fields) - len(raw))
            get = dict(zip(fields, raw))
            r = {f: 0 if get[f] == "nil" else int(get[f]) for f in numbers}
            r.update({f: [] if get[f] == "nil" else [int(n) for n in get[f][1:-1].split(",")] for f in lists})
            r.update({f: get[f] for f in words})  # as they are written, only to look at
            r["name"] = get["name"]
            quests[int(m[1])], rows[int(m[1])] = r, (i, raw, {f: r[f] for f in numbers | lists})
    change(quests)
    for qid, (i, raw, was) in rows.items():
        changed = {f: v for f, v in quests[qid].items() if f in was and v != was[f]}
        for f, v in changed.items():
            raw[fields.index(f)] = "nil" if not v else "{" + ",".join(map(str, v)) + "}" if f in lists else str(v)
        if changed:
            while raw[-1] == "nil":
                raw.pop()
            lines[i] = f"[{qid}]={{{','.join(raw)}}},"
    open(path, "w", encoding="utf-8").write("\n".join(lines))


def main():
    done = {}
    edit(numbers={"side", "races", "classes", "flags", "bc_for", "nxt"},
         lists={"st_npc", "st_obj", "st_item", "pre_all", "pre_any", "excl", "lock_by", "obj_item", "first"},
         change=lambda quests: done.update(link(quests, read_next())))
    for what, l in done.items():
        print(what, len(l))
    return done


if __name__ == "__main__":
    main()
