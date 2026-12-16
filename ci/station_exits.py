#!/usr/bin/env python3
"""Numbered street exits per station from the OpenStreetMap station detail (ci/osm_stations.py).

Usage: station_exits.py stations_detail.json godot/data/station_exits.json
Writes {station name: {"exits": [{ref, x, z, lift}], "platforms": [{level, ref, pts}],
"levels": [{level, name, pts}], "passages": [{layer, pts}]}} in game metres.
Exits without a number are left out.
"""
import json, re, sys

src = json.load(open(sys.argv[1]))
out = {}
def norm(n):
    n = (n or "").replace("臺", "台").strip()
    for suf in ("火車站", "車站", "站"):
        if n.endswith(suf) and len(n) > len(suf) + 1:
            n = n[: -len(suf)]
    return n.replace("高鐵", "").replace("捷運", "").strip()
for s in src["stations"]:
    if s.get("station") not in ("subway", "train", ""):
        continue
    lifts = [f["pts"][0] for f in s["features"] if f["k"] == "lift"]
    ex = []
    for f in s["features"]:
        if f["k"] != "exit":
            continue
        t = f["tags"]
        ref = t.get("ref", "")
        if not ref:
            m = re.match(r"^(\d+[A-Za-z]?)\s*號", t.get("name", ""))
            ref = m.group(1) if m else ""
        if not re.match(r"^[0-9]+[A-Za-z]?$", ref):
            continue
        x, z = f["pts"][0]
        lift = any((lx - x) ** 2 + (lz - z) ** 2 < 15 ** 2 for lx, lz in lifts)
        ex.append({"ref": ref, "x": x, "z": z, "lift": lift})
    plats, levels, passes = [], [], []
    for f in s["features"]:
        t = f["tags"]
        if f["k"] == "platform" and len(f["pts"]) >= 3:
            plats.append({"level": t.get("level", t.get("layer", "")), "ref": t.get("ref", ""), "name": t.get("name", ""), "pts": f["pts"]})
        elif f["k"] == "indoor" and t.get("indoor") == "level" and len(f["pts"]) >= 4:
            levels.append({"level": t.get("level", ""), "name": t.get("name", ""), "pts": f["pts"]})
        elif f["k"] == "indoor" and t.get("highway") in ("footway", "corridor") and len(f["pts"]) >= 2:
            passes.append({"layer": t.get("layer", t.get("level", "")), "pts": f["pts"]})
    if not ex and not plats:
        continue
    ex.sort(key=lambda e: (int(re.match(r"\d+", e["ref"]).group()), e["ref"]))
    for key in {s["name"], norm(s["name"]), s["name"].replace("臺", "台")}:
        have = out.setdefault(key, {"exits": [], "platforms": [], "levels": [], "passages": [], "en": ""})
        if s.get("en") and not have["en"]:
            have["en"] = s["en"]
        for e in ex:
            if not any(abs(e["x"] - h["x"]) < 3 and abs(e["z"] - h["z"]) < 3 for h in have["exits"]):
                have["exits"].append(e)
        for kname, items in (("platforms", plats), ("levels", levels), ("passages", passes)):
            for it in items:
                if it not in have[kname]:
                    have[kname].append(it)
json.dump(out, open(sys.argv[2], "w"), ensure_ascii=False, separators=(",", ":"))
print("stations", len(out), "exits", sum(len(v["exits"]) for v in out.values()), "platforms", sum(len(v["platforms"]) for v in out.values()))
