#!/usr/bin/env python3
"""Turn the OpenStreetMap Taiwan extract into game tiles.

Writes into OUT (default godot/data/tw):
  meta.json        origin, tile size, tile list, bounds
  t_<tx>_<tz>.bin  roads, rails, buildings, stations, land mask for one 2048 m tile
  overview.bin     simplified main roads, rail lines and coastline for the full map
  services.json    train services (THSR, TRA, KRT) as polylines with their stops

Game axes: +x east, +z south, metres, origin at KRT Shihjia (獅甲) station.
"""
import json, math, os, struct, sys, heapq, collections
import osmium

PBF = sys.argv[1]
OUT = sys.argv[2] if len(sys.argv) > 2 else "godot/data/tw"
LAND = sys.argv[3] if len(sys.argv) > 3 else ""
TILE = 2048.0
Q = 4.0                      # int16 units per metre (0.25 m)
MAXSEG = 200.0
LAT0, LON0 = 22.6227, 120.3021   # replaced by the 獅甲 station node when found

ROAD_CLASS = {
    "motorway": 0, "motorway_link": 0, "trunk": 1, "trunk_link": 1,
    "primary": 2, "primary_link": 2, "secondary": 3, "secondary_link": 3,
    "tertiary": 4, "tertiary_link": 4, "unclassified": 5, "residential": 5,
    "living_street": 6, "pedestrian": 6, "service": 7,
}
ROAD_LANES = [6, 4, 4, 3, 2, 2, 1, 1]

def norm(n):
    n = (n or "").replace("臺", "台").strip()
    for suf in ("火車站", "車站", "站"):
        if n.endswith(suf) and len(n) > len(suf) + 1:
            n = n[: -len(suf)]
    return n.replace("高鐵", "").replace("捷運", "").strip()

class H(osmium.SimpleHandler):
    def __init__(self):
        super().__init__()
        self.roads, self.rails, self.blds, self.stations, self.coast = [], [], [], [], []
        self.places = []

    def node(self, n):
        t = n.tags
        pl = t.get("place")
        if pl in ("city", "town", "suburb", "village", "quarter", "neighbourhood") and t.get("name"):
            rank = {"city": 0, "town": 1, "suburb": 2, "quarter": 3, "village": 3, "neighbourhood": 4}[pl]
            self.places.append((rank, t.get("name:zh-Hant") or t.get("name"), n.location.lat, n.location.lon))
        rw = t.get("railway", "")
        if rw in ("station", "halt") or (t.get("public_transport") == "station" and t.get("train") == "yes"):
            name = t.get("name:zh-Hant") or t.get("name", "")
            if not name:
                return
            op = (t.get("operator", "") + t.get("network", "") + t.get("name", ""))
            st = t.get("station", "")
            if "高鐵" in op or "高速鐵路" in op or "THSR" in op:
                kind = 1
            elif st in ("subway", "light_rail") or "捷運" in op or "Metro" in op or "輕軌" in op:
                kind = 2 if st != "light_rail" else 3
            else:
                kind = 0
            self.stations.append((kind, name, n.location.lat, n.location.lon))

    def way(self, w):
        t = w.tags
        try:
            pts = [(nd.location.lat, nd.location.lon) for nd in w.nodes]
        except osmium.InvalidLocationError:
            return
        if len(pts) < 2:
            return
        hw = t.get("highway")
        if hw in ROAD_CLASS:
            c = ROAD_CLASS[hw]
            if hw == "service" and t.get("service") in ("parking_aisle", "driveway", "drive-through"):
                return
            lanes = ROAD_LANES[c]
            try:
                lanes = max(1, min(8, int(t.get("lanes", str(lanes)).split(";")[0])))
            except ValueError:
                pass
            self.roads.append((c, lanes, t.get("name", ""), t.get("bridge") == "yes", pts, [nd.ref for nd in w.nodes]))
            return
        rw = t.get("railway")
        if rw in ("rail", "subway", "light_rail", "construction") and rw != "construction":
            if t.get("service") in ("yard", "siding", "spur", "crossover"):
                kindx = -1
            else:
                kindx = 0
            name = t.get("name", "")
            if rw == "subway":
                k = 2
            elif rw == "light_rail":
                k = 3
            elif t.get("highspeed") == "yes" or "高鐵" in name or "高速鐵路" in name or "高速鐵路" in t.get("operator", "") or "高鐵" in t.get("operator", ""):
                k = 1
            else:
                k = 0
            self.rails.append((k, name, kindx, pts, [nd.ref for nd in w.nodes], t.get("bridge") == "yes", t.get("tunnel") == "yes"))
            return
        if "building" in t and w.is_closed() and len(pts) >= 4:
            h = 0.0
            try:
                if "height" in t:
                    h = float(str(t["height"]).replace("m", "").split(";")[0])
                elif "building:levels" in t:
                    h = float(str(t["building:levels"]).split(";")[0]) * 3.2
            except ValueError:
                h = 0.0
            self.blds.append((h, t.get("building"), t.get("name", ""), pts[:-1]))
            return
        if t.get("natural") == "coastline":
            self.coast.append(pts)

print("reading", PBF, flush=True)
h = H()
h.apply_file(PBF, locations=True, idx="flex_mem")
print("roads", len(h.roads), "rails", len(h.rails), "buildings", len(h.blds), "stations", len(h.stations), "coast", len(h.coast), flush=True)

for k, name, lat, lon in h.stations:
    if k == 2 and norm(name) == "獅甲":
        LAT0, LON0 = lat, lon
        break
print("origin", LAT0, LON0)

def proj(lat, lon):
    return ((lon - LON0) * 111320.0 * math.cos(math.radians(lat)), (LAT0 - lat) * 110574.0)

def densify(xy):
    out = [xy[0]]
    for i in range(1, len(xy)):
        ax, az = out[-1]
        bx, bz = xy[i]
        d = math.hypot(bx - ax, bz - az)
        n = int(d // MAXSEG)
        for k in range(1, n + 1):
            f = k / (n + 1)
            out.append((ax + (bx - ax) * f, az + (bz - az) * f))
        out.append((bx, bz))
    return out

def tkey(x, z):
    return (int(math.floor(x / TILE)), int(math.floor(z / TILE)))

def split_by_tile(xy):
    """Chunks of a polyline per tile; each chunk keeps the point that leaves the tile."""
    chunks = []
    cur = [xy[0]]
    ck = tkey(*xy[0])
    for p in xy[1:]:
        k = tkey(*p)
        cur.append(p)
        if k != ck:
            chunks.append((ck, cur))
            cur = [cur[-2], p]
            ck = k
    if len(cur) >= 2:
        chunks.append((ck, cur))
    return chunks

def q(v, c):
    return max(-32767, min(32767, int(round((v - c) * Q))))

tiles = collections.defaultdict(lambda: {"r": [], "l": [], "b": [], "s": []})

def tcenter(k):
    return ((k[0] + 0.5) * TILE, (k[1] + 0.5) * TILE)

for c, lanes, name, bridge, pts, refs in h.roads:
    xy = densify([proj(*p) for p in pts])
    for k, ch in split_by_tile(xy):
        tiles[k]["r"].append((c, lanes, name, bridge, ch))
for k_, name, svc, pts, refs, bridge, tunnel in h.rails:
    if svc < 0 and k_ != 2:
        continue
    xy = densify([proj(*p) for p in pts])
    for k, ch in split_by_tile(xy):
        tiles[k]["l"].append((k_, name, bridge, tunnel, ch))
def area(xy):
    a = 0.0
    for i in range(len(xy)):
        x0, z0 = xy[i - 1]
        x1, z1 = xy[i]
        a += x0 * z1 - x1 * z0
    return a * 0.5

def obb(xy):
    best = None
    for i in range(len(xy)):
        ax, az = xy[i - 1]
        bx, bz = xy[i]
        L = math.hypot(bx - ax, bz - az)
        if L < 0.5:
            continue
        ux, uz = (bx - ax) / L, (bz - az) / L
        us = [x * ux + z * uz for x, z in xy]
        vs = [-x * uz + z * ux for x, z in xy]
        w, d = max(us) - min(us), max(vs) - min(vs)
        if best is None or w * d < best[0]:
            cu, cv = (max(us) + min(us)) * 0.5, (max(vs) + min(vs)) * 0.5
            best = (w * d, cu * ux - cv * uz, cu * uz + cv * ux, w * 0.5, d * 0.5, math.atan2(uz, ux))
    return best

def hrand(x, z):
    v = math.sin(x * 12.9898 + z * 78.233) * 43758.5453
    return v - math.floor(v)

for hgt, typ, name, pts in h.blds:
    xy = [proj(*p) for p in pts]
    if area(xy) < 0:
        xy.reverse()
    A = abs(area(xy))
    if A < 12.0:
        continue
    ob = obb(xy)
    if ob is None:
        continue
    cx, cz = ob[1], ob[2]
    if hgt <= 0.0:
        r = hrand(cx, cz)
        if typ in ("house", "detached", "shed", "garage", "roof", "hut", "farm_auxiliary", "greenhouse"):
            hgt = 4.0 + r * 4.0
        elif A < 60:
            hgt = 7.0 + r * 6.0
        elif A < 400:
            hgt = 10.0 + r * 9.0       # three to six storey street houses
        elif A < 2500:
            hgt = 14.0 + r * 18.0
        else:
            hgt = 12.0 + r * 12.0      # big footprints are often factories and malls
        est = 1
    else:
        est = 0
    tiles[tkey(cx, cz)]["b"].append((hgt, est, ob, xy))
for kind, name, lat, lon in h.stations:
    x, z = proj(lat, lon)
    tiles[tkey(x, z)]["s"].append((kind, name, x, z))

# ---------------------------------------------------------------- land mask
MASK = 64
land_polys = []
if LAND and os.path.exists(LAND):
    gj = json.load(open(LAND))
    for f in gj["features"]:
        g = f["geometry"]
        polys = [g["coordinates"]] if g["type"] == "Polygon" else g["coordinates"]
        for poly in polys:
            rings = [[proj(lat, lon) for lon, lat in ring] for ring in poly]
            land_polys.append(rings)
    print("land polygons", len(land_polys), flush=True)

from PIL import Image, ImageDraw
def land_mask(k):
    if not land_polys:
        return b"\xff" * (MASK * MASK // 8)
    x0, z0 = k[0] * TILE, k[1] * TILE
    im = Image.new("1", (MASK, MASK), 0)
    d = ImageDraw.Draw(im)
    s = MASK / TILE
    for rings in land_polys:
        bx = [p[0] for p in rings[0]]
        bz = [p[1] for p in rings[0]]
        if max(bx) < x0 or min(bx) > x0 + TILE or max(bz) < z0 or min(bz) > z0 + TILE:
            continue
        for i, ring in enumerate(rings):
            d.polygon([((x - x0) * s, (z - z0) * s) for x, z in ring], fill=1 if i == 0 else 0)
    return im.tobytes()

def s8(t):
    b = (t or "").encode("utf-8")[:255]
    return struct.pack("<B", len(b)) + b

def pts_bytes(ch, cx, cz):
    return struct.pack("<H", len(ch)) + b"".join(struct.pack("<hh", q(x, cx), q(z, cz)) for x, z in ch)

os.makedirs(OUT, exist_ok=True)
index = []
total = 0
for k, T in tiles.items():
    if not (T["r"] or T["b"] or T["l"] or T["s"]):
        continue
    cx, cz = tcenter(k)
    out = bytearray(b"TWT1")
    out += struct.pack("<IIII", len(T["r"]), len(T["l"]), len(T["b"]), len(T["s"]))
    out += land_mask(k)
    for c, lanes, name, bridge, ch in T["r"]:
        out += struct.pack("<BBB", c, lanes, 1 if bridge else 0) + s8(name) + pts_bytes(ch, cx, cz)
    for kk, name, bridge, tunnel, ch in T["l"]:
        out += struct.pack("<BBB", kk, 1 if bridge else 0, 1 if tunnel else 0) + s8(name) + pts_bytes(ch, cx, cz)
    for hgt, est, ob, xy in T["b"]:
        _a, ox, oz, hx, hz, yaw = ob
        out += struct.pack("<HBhhHHh", int(min(hgt, 600.0) * 10), est, q(ox, cx), q(oz, cz),
                           min(65535, int(hx * Q)), min(65535, int(hz * Q)), int(round(yaw * 10000)))
        out += pts_bytes(xy, cx, cz)
    for kind, name, x, z in T["s"]:
        out += struct.pack("<Bhh", kind, q(x, cx), q(z, cz)) + s8(name)
    fn = os.path.join(OUT, "t_%d_%d.bin" % k)
    open(fn, "wb").write(out)
    total += len(out)
    index.append([k[0], k[1], len(T["r"]), len(T["b"])])
print("tiles", len(index), "bytes", total, flush=True)

# ---------------------------------------------------------------- overview for the full map
def simplify(xy, tol):
    if len(xy) < 3:
        return xy
    keep = [xy[0]]
    for p in xy[1:-1]:
        if math.hypot(p[0] - keep[-1][0], p[1] - keep[-1][1]) >= tol:
            keep.append(p)
    keep.append(xy[-1])
    return keep

ov = bytearray(b"TWO1")
items = []
for c, lanes, name, bridge, pts, refs in h.roads:
    if c <= 3:
        items.append((0, c, simplify([proj(*p) for p in pts], 40.0 if c <= 1 else 60.0)))
for k_, name, svc, pts, refs, bridge, tunnel in h.rails:
    if svc >= 0:
        items.append((1, k_, simplify([proj(*p) for p in pts], 40.0)))
for pts in h.coast:
    items.append((2, 0, simplify([proj(*p) for p in pts], 50.0)))
ov += struct.pack("<I", len(items))
for kind, c, xy in items:
    ov += struct.pack("<BBI", kind, c, len(xy)) + b"".join(struct.pack("<ff", x, z) for x, z in xy)
open(os.path.join(OUT, "overview.bin"), "wb").write(ov)
print("overview items", len(items), "bytes", len(ov), flush=True)

# ---------------------------------------------------------------- rail graph and services
# Double track lines only join at crossovers, so crossovers and sidings stay in the graph,
# just made dearer, and loose way ends are tied to nearby track of the same kind.
graph = {k: collections.defaultdict(list) for k in range(4)}
coords = {}
level = {}
ends = {k: [] for k in range(4)}
for k_, name, svc, pts, refs, bridge, tunnel in h.rails:
    lv = 1 if bridge else (-1 if tunnel else 0)
    cost = 1.0 if svc >= 0 else 3.0
    for i in range(len(refs)):
        coords[refs[i]] = proj(*pts[i])
        if svc >= 0 and (lv != 0 or refs[i] not in level):
            level[refs[i]] = lv
        elif refs[i] not in level:
            level[refs[i]] = lv
    for i in range(1, len(refs)):
        a_, b_ = refs[i - 1], refs[i]
        d = math.hypot(coords[a_][0] - coords[b_][0], coords[a_][1] - coords[b_][1]) * cost
        graph[k_][a_].append((b_, d))
        graph[k_][b_].append((a_, d))
    ends[k_].append(refs[0])
    ends[k_].append(refs[-1])

CELL = 250.0
grid = {k: collections.defaultdict(list) for k in range(4)}
for k_ in range(4):
    for n in graph[k_]:
        cx, cz = coords[n]
        grid[k_][(int(cx // CELL), int(cz // CELL))].append(n)

def near_nodes(kind, x, z, r):
    out = []
    gx, gz = int(x // CELL), int(z // CELL)
    rr = int(r // CELL) + 1
    for i in range(gx - rr, gx + rr + 1):
        for j in range(gz - rr, gz + rr + 1):
            for n in grid[kind].get((i, j), ()):
                cx, cz = coords[n]
                d = math.hypot(cx - x, cz - z)
                if d <= r:
                    out.append((d, n))
    out.sort()
    return out

links = 0
for k_ in range(4):
    for e in ends[k_]:
        ex, ez = coords[e]
        nb = set(v for v, _ in graph[k_][e])
        for d, n in near_nodes(k_, ex, ez, 30.0):
            if n == e or n in nb:
                continue
            w = d * 1.5 + 5.0
            graph[k_][e].append((n, w))
            graph[k_][n].append((e, w))
            links += 1
            break
print("rail graph", {k: len(graph[k]) for k in range(4)}, "joins", links, flush=True)

def leg(kind, sources, targets):
    # Dijkstra from any source to the closest of the targets
    tset = set(targets)
    dist = {}
    prev = {}
    pq = []
    for s0 in sources:
        dist[s0] = 0.0
        pq.append((0.0, s0))
    heapq.heapify(pq)
    hit = None
    while pq:
        d, u = heapq.heappop(pq)
        if d > dist.get(u, 1e18):
            continue
        if u in tset:
            hit = u
            break
        if d > 400000.0:
            break
        for v, w in graph[kind][u]:
            nd = d + w
            if nd < dist.get(v, 1e18):
                dist[v] = nd
                prev[v] = u
                heapq.heappush(pq, (nd, v))
    if hit is None:
        return None
    out = [hit]
    while out[-1] in prev:
        out.append(prev[out[-1]])
    return out[::-1]

by_name = collections.defaultdict(list)
for kind, name, lat, lon in h.stations:
    by_name[(kind, norm(name))].append(proj(lat, lon))

def station_pts(kind, s):
    key = norm(s)
    for k2 in ([kind] + [k for k in range(4) if k != kind]):
        if by_name.get((k2, key)):
            return by_name[(k2, key)]
    # renamed or decorated names, such as 左營(舊城)
    for (k2, nm), v in by_name.items():
        if k2 == kind and (nm.startswith(key) or (key in nm and len(nm) <= len(key) + 4)):
            return v
    return None

SERVICES = [
    {"id": "thsr", "kind": 1, "name": "台灣高鐵", "train": "700T", "vmax": 83.0,
     "stops": ["南港", "台北", "板橋", "桃園", "新竹", "苗栗", "台中", "彰化", "雲林", "嘉義", "台南", "左營"]},
    {"id": "tra_west", "kind": 0, "name": "台鐵 西部幹線 自強號", "train": "EMU3000", "vmax": 36.0,
     "stops": ["屏東", "高雄", "新左營", "岡山", "台南", "新營", "嘉義", "斗六", "員林", "彰化", "台中", "豐原", "苗栗", "竹南", "新竹", "中壢", "桃園", "板橋", "台北", "松山", "南港"]},
    {"id": "tra_local_ks", "kind": 0, "name": "台鐵 區間車", "train": "EMU900", "vmax": 30.0,
     "stops": ["潮州", "屏東", "鳳山", "科工館", "民族", "高雄", "三塊厝", "鼓山", "內惟", "美術館", "左營", "新左營", "楠梓", "橋頭", "岡山", "路竹", "大湖", "台南"]},
    {"id": "krt_red", "kind": 2, "name": "高雄捷運 紅線", "train": "KRT", "vmax": 22.0,
     "stops": ["小港", "高雄國際機場", "草衙", "前鎮高中", "凱旋", "獅甲", "三多商圈", "中央公園", "美麗島", "高雄車站", "後驛", "凹子底", "巨蛋", "生態園區", "左營", "世運", "油廠國小", "楠梓科技園區", "後勁", "都會公園", "青埔", "橋頭糖廠", "橋頭火車站", "岡山車站"]},
    {"id": "krt_orange", "kind": 2, "name": "高雄捷運 橘線", "train": "KRT", "vmax": 22.0,
     "stops": ["哈瑪星", "鹽埕埔", "前金", "美麗島", "信義國小", "文化中心", "五塊厝", "苓雅運動園區", "衛武營", "鳳山西站", "鳳山", "大東", "鳳山國中", "大寮"]},
]
services = []
for sv in SERVICES:
    k_ = sv["kind"]
    found = []
    for s in sv["stops"]:
        pts_ = station_pts(k_, s)
        if not pts_:
            print("  missing stop", sv["id"], s)
            continue
        cands = []
        for (x, z) in pts_:
            nn = near_nodes(k_, x, z, 700.0)
            if nn:
                lim = nn[0][0] + 40.0
                cands += [n for d, n in nn if d <= lim][:80]
        if not cands:
            print("  stop off the line", sv["id"], s)
            continue
        found.append((s, cands, pts_[0][0], pts_[0][1]))
    if len(found) < 2:
        print("skip service", sv["id"])
        continue
    line = []
    lev = []
    stops = []
    acc = 0.0
    ok = True
    cur = None
    for i, (s, cands, x, z) in enumerate(found):
        if i == 0:
            continue
        src = [cur] if cur is not None else found[0][1]
        p = leg(k_, src, cands)
        px, pz = found[i - 1][2], found[i - 1][3]
        straight = math.hypot(x - px, z - pz)
        plen = 0.0
        if p:
            for j in range(1, len(p)):
                plen += math.hypot(coords[p[j]][0] - coords[p[j - 1]][0], coords[p[j]][1] - coords[p[j - 1]][1])
        if not p or plen > straight * 2.2 + 1500.0:
            print("  bad leg", sv["id"], found[i - 1][0], "->", s, "path km", round(plen / 1000, 1) if p else None, "straight km", round(straight / 1000, 1))
            ok = False
            a0 = coords[cur] if cur is not None else (px, pz)
            b0 = coords[cands[0]]
            nseg = max(1, int(math.hypot(b0[0] - a0[0], b0[1] - a0[1]) // 50.0))
            pts_line = [(a0[0] + (b0[0] - a0[0]) * t / nseg, a0[1] + (b0[1] - a0[1]) * t / nseg) for t in range(nseg + 1)]
            levs = [0] * len(pts_line)
            cur = cands[0]
        else:
            pts_line = [coords[n] for n in p]
            levs = [level.get(n, 0) for n in p]
            cur = p[-1]
        if not line:
            line.append(pts_line[0])
            lev.append(levs[0])
            stops.append({"name": found[0][0], "d": 0.0})
        for c, lv in zip(pts_line[1:], levs[1:]):
            acc += math.hypot(c[0] - line[-1][0], c[1] - line[-1][1])
            line.append(c)
            lev.append(lv)
        stops.append({"name": s, "d": round(acc, 1)})
    # height profile: viaducts, ground and tunnels, eased with ramps
    up = 14.0 if k_ == 1 else 10.0
    down = -14.0
    hts = [up if v > 0 else (down if v < 0 else 0.0) for v in lev]
    dist = [0.0]
    for i in range(1, len(line)):
        dist.append(dist[-1] + math.hypot(line[i][0] - line[i - 1][0], line[i][1] - line[i - 1][1]))
    grade = 0.035
    for i in range(1, len(hts)):
        hts[i] = max(hts[i], hts[i - 1] - grade * (dist[i] - dist[i - 1])) if hts[i] < hts[i - 1] else min(hts[i], hts[i - 1] + grade * (dist[i] - dist[i - 1]))
    for i in range(len(hts) - 2, -1, -1):
        hts[i] = max(hts[i], hts[i + 1] - grade * (dist[i + 1] - dist[i])) if hts[i] < hts[i + 1] else min(hts[i], hts[i + 1] + grade * (dist[i + 1] - dist[i]))
    # stations sit level: take the height at each stop
    keep = [0]
    for i in range(1, len(line) - 1):
        if dist[i] - dist[keep[-1]] >= 6.0 or abs(hts[i] - hts[keep[-1]]) > 0.5:
            keep.append(i)
    keep.append(len(line) - 1)
    simp = [line[i] for i in keep]
    sh = [hts[i] for i in keep]
    for st_ in stops:
        j = min(range(len(keep)), key=lambda m: abs(dist[keep[m]] - st_["d"]))
        st_["y"] = round(sh[j], 1)
    services.append({"id": sv["id"], "name": sv["name"], "train": sv["train"], "kind": k_, "vmax": sv["vmax"],
                     "length": round(acc, 1), "stops": stops,
                     "line": [[round(x, 1), round(z, 1), round(y, 1)] for (x, z), y in zip(simp, sh)]})
    print("service", sv["id"], "stops", len(stops), "km", round(acc / 1000, 1), "points", len(simp), "ok" if ok else "with gaps", flush=True)

json.dump({"services": services}, open(os.path.join(OUT, "services.json"), "w"), ensure_ascii=False)
xs = [t[0] for t in index]
zs = [t[1] for t in index]
json.dump({"origin": [LAT0, LON0], "tile": TILE, "q": Q, "mask": MASK,
           "bounds": [min(xs), min(zs), max(xs), max(zs)],
           "tiles": [[t[0], t[1]] for t in index],
           "places": [[r, n, round(proj(la, lo)[0], 1), round(proj(la, lo)[1], 1)] for r, n, la, lo in h.places]},
          open(os.path.join(OUT, "meta.json"), "w"))
print("done")
