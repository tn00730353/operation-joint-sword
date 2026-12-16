#!/usr/bin/env python3
"""Station detail from OpenStreetMap: exits, platforms, stairs, escalators, lifts and indoor areas.

Usage: osm_stations.py taiwan.osm.pbf out.json LAT0 LON0

Keeps every feature within 500 m of a rail or metro station node that helps build a walkable station:
  exits      railway=subway_entrance / train_station_entrance, entrance=* with a ref or name
  platforms  railway=platform, public_transport=platform
  steps      highway=steps (conveying=* marks escalators)
  lifts      highway=elevator
  indoor     indoor=*, and footways that are tunnels or have a level
  halls      building=train_station, railway=station areas
Points are game metres from the origin (+x east, +z south), the same projection as osm_tiles.py.
"""
import json, math, sys, collections
import osmium

PBF, OUT = sys.argv[1], sys.argv[2]
LAT0, LON0 = float(sys.argv[3]), float(sys.argv[4])
R = 500.0
KEEP = ("name", "name:zh-Hant", "name:en", "ref", "level", "layer", "conveying", "incline", "indoor",
        "building", "railway", "highway", "public_transport", "width", "height", "colour", "station",
        "operator", "network", "wheelchair", "tunnel", "covered", "entrance", "door", "local_ref",
        "building:levels", "building:levels:underground", "min_level", "max_level", "repeat_on", "level:ref")

def proj(lat, lon):
    return ((lon - LON0) * 111320.0 * math.cos(math.radians(lat)), (LAT0 - lat) * 110574.0)

class Stations(osmium.SimpleHandler):
    def __init__(self):
        super().__init__()
        self.st = []
    def node(self, n):
        t = n.tags
        if t.get("railway") in ("station", "halt") and t.get("name"):
            x, z = proj(n.location.lat, n.location.lon)
            self.st.append({"name": t.get("name:zh-Hant") or t.get("name"), "en": t.get("name:en", ""),
                            "station": t.get("station", ""), "operator": t.get("operator", ""),
                            "network": t.get("network", ""), "x": round(x, 2), "z": round(z, 2)})

h1 = Stations()
h1.apply_file(PBF)
print("stations", len(h1.st), flush=True)
CELL = R
grid = collections.defaultdict(list)
for i, s in enumerate(h1.st):
    grid[(int(s["x"] // CELL), int(s["z"] // CELL))].append(i)

def near(x, z):
    gx, gz = int(x // CELL), int(z // CELL)
    best, bd = -1, R
    for dx in (-1, 0, 1):
        for dz in (-1, 0, 1):
            for i in grid.get((gx + dx, gz + dz), ()):
                s = h1.st[i]
                d = math.hypot(s["x"] - x, s["z"] - z)
                if d < bd:
                    best, bd = i, d
    return best

def kind(t):
    rw, hw = t.get("railway", ""), t.get("highway", "")
    if rw in ("subway_entrance", "train_station_entrance"):
        return "exit"
    if "entrance" in t and (t.get("ref") or t.get("name")):
        return "exit"
    if rw == "platform" or t.get("public_transport") == "platform" and t.get("train") != "no" and hw != "bus_stop":
        return "platform"
    if hw == "steps":
        return "steps"
    if hw == "elevator":
        return "lift"
    if t.get("indoor") or (hw in ("footway", "corridor", "pedestrian") and ("level" in t or t.get("tunnel") or t.get("indoor"))):
        return "indoor"
    if t.get("building") == "train_station" or (rw == "station" and t.get("type") != "node"):
        return "hall"
    if t.get("building") and (t.get("level") or t.get("building:levels:underground")) and t.get("building") in ("transportation", "roof"):
        return "hall"
    return ""

def tags(t):
    return {k: t[k] for k in KEEP if k in t}

class Feat(osmium.SimpleHandler):
    def __init__(self):
        super().__init__()
        self.out = collections.defaultdict(list)
    def node(self, n):
        k = kind(n.tags)
        if not k or k in ("platform", "hall"):
            return
        x, z = proj(n.location.lat, n.location.lon)
        i = near(x, z)
        if i >= 0:
            self.out[i].append({"k": k, "id": n.id, "tags": tags(n.tags), "pts": [[round(x, 2), round(z, 2)]]})
    def way(self, w):
        k = kind(w.tags)
        if not k:
            return
        try:
            pts = [proj(nd.location.lat, nd.location.lon) for nd in w.nodes]
        except osmium.InvalidLocationError:
            return
        if not pts:
            return
        cx = sum(p[0] for p in pts) / len(pts)
        cz = sum(p[1] for p in pts) / len(pts)
        i = near(cx, cz)
        if i >= 0:
            self.out[i].append({"k": k, "id": w.id, "tags": tags(w.tags),
                                "pts": [[round(x, 2), round(z, 2)] for x, z in pts]})

h2 = Feat()
h2.apply_file(PBF, locations=True)
res = []
for i, fs in h2.out.items():
    s = dict(h1.st[i])
    s["features"] = fs
    res.append(s)
res.sort(key=lambda s: (-len(s["features"]), s["name"]))
json.dump({"origin": [LAT0, LON0], "stations": res}, open(OUT, "w"), ensure_ascii=False, separators=(",", ":"))
cnt = collections.Counter(f["k"] for s in res for f in s["features"])
print("stations with detail", len(res), dict(cnt), flush=True)
for s in res[:40]:
    c = collections.Counter(f["k"] for f in s["features"])
    print(" ", s["name"], s["station"], dict(c))
