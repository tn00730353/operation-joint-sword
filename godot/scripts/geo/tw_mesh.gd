class_name TWMesh
extends RefCounted
## Builds mesh arrays for one tile. Runs on a worker thread, so it touches no nodes.

const SUB := 4          # buildings are split into SUB x SUB pieces per tile for culling
const GRID := 32.0      # building lookup grid, metres

## +1 when the footprint winds one way, -1 the other: Vector2(e.y, -e.x) * wind(pts) is the outward
## normal of every edge, also on L shaped and other concave footprints where a test against the
## centre points the wrong way.
static func wind(pts: PackedVector2Array) -> float:
	var a := 0.0
	var n := pts.size()
	for i in n:
		var p := pts[i]
		var q := pts[(i + 1) % n]
		a += p.x * q.y - q.x * p.y
	return 1.0 if a >= 0.0 else -1.0

static func _surf() -> Dictionary:
	return {"v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(),
		"uv2": PackedVector2Array(), "c": PackedColorArray(), "i": PackedInt32Array()}

static func road_half(c: int, lanes: int) -> float:
	if c >= 7:
		return 2.2
	if c == 6:
		return 2.6
	return maxf(2.8, lanes * 1.65 + (0.8 if c <= 3 else 0.3))

static func ribbon(s: Dictionary, pts: PackedVector2Array, hw: float, y: float, walk: bool) -> void:
	var n := pts.size()
	if n < 2:
		return
	var v: PackedVector3Array = s["v"]
	var nn: PackedVector3Array = s["n"]
	var uv: PackedVector2Array = s["uv"]
	var uv2: PackedVector2Array = s["uv2"]
	var ix: PackedInt32Array = s["i"]
	var base := v.size()
	var along := 0.0
	for i in n:
		var a := pts[maxi(i - 1, 0)]
		var b := pts[mini(i + 1, n - 1)]
		var t := (b - a)
		if t.length_squared() < 0.0001:
			t = Vector2(1, 0)
		t = t.normalized()
		var nr := Vector2(-t.y, t.x)
		# keep the width at bends
		if i > 0 and i < n - 1:
			var t1 := (pts[i] - pts[i - 1]).normalized()
			var t2 := (pts[i + 1] - pts[i]).normalized()
			var mid := Vector2(-(t1.y + t2.y), t1.x + t2.x)
			if mid.length() > 0.2:
				mid = mid.normalized()
				var k := clampf(1.0 / maxf(mid.dot(Vector2(-t1.y, t1.x)), 0.35), 1.0, 2.5)
				nr = mid * k
		if i > 0:
			along += pts[i].distance_to(pts[i - 1])
		var l := pts[i] + nr * hw
		var r := pts[i] - nr * hw
		v.append(Vector3(l.x, y, l.y))
		v.append(Vector3(r.x, y, r.y))
		nn.append(Vector3.UP)
		nn.append(Vector3.UP)
		uv.append(Vector2(hw, along))
		uv.append(Vector2(-hw, along))
		var w2 := Vector2(hw, 1.0 if walk else 0.0)
		uv2.append(w2)
		uv2.append(w2)
		if i > 0:
			var q := base + (i - 1) * 2
			ix.append_array([q, q + 2, q + 1, q + 1, q + 2, q + 3])
	s["v"] = v
	s["n"] = nn
	s["uv"] = uv
	s["uv2"] = uv2
	s["i"] = ix

## The same line moved sideways by off metres (right of travel is positive).
static func offset_line(pts: PackedVector2Array, off: float) -> PackedVector2Array:
	var n := pts.size()
	var out := PackedVector2Array()
	out.resize(n)
	for i in n:
		var a := pts[maxi(i - 1, 0)]
		var b := pts[mini(i + 1, n - 1)]
		var t := b - a
		if t.length_squared() < 0.0001:
			t = Vector2(1, 0)
		t = t.normalized()
		out[i] = pts[i] + Vector2(-t.y, t.x) * off
	return out

## Track bed, sleepers and two rails, at height y. Bridges also get piers every 30 m.
static func track(bed: Dictionary, steel: Dictionary, pts: PackedVector2Array, y: float, piers: PackedVector3Array) -> void:
	ribbon(bed, pts, 2.1 if y < 1.0 else 3.4, y, false)
	for side: float in [-0.72, 0.72]:
		ribbon(steel, offset_line(pts, side), 0.045, y + 0.2, false)
	if y > 1.0:
		var acc := 15.0
		for k in range(1, pts.size()):
			var a := pts[k - 1]
			var b := pts[k]
			var L := a.distance_to(b)
			if L < 0.01:
				continue
			while acc < L:
				var q := a + (b - a) * (acc / L)
				piers.append(Vector3(q.x, y, q.y))
				acc += 30.0
			acc -= L

static func hash2(p: Vector2) -> float:
	var h := sin(p.x * 12.9898 + p.y * 78.233) * 43758.5453
	return h - floorf(h)

## Facade colours seen on Kaohsiung streets: beige and cream 二丁掛 tile, salmon pink, pale grey,
## white mosaic, brick brown, washed concrete.
const TINTS := [
	Color(0.80, 0.74, 0.64), Color(0.86, 0.82, 0.74), Color(0.78, 0.62, 0.55), Color(0.70, 0.70, 0.68),
	Color(0.88, 0.87, 0.84), Color(0.58, 0.44, 0.36), Color(0.62, 0.62, 0.60), Color(0.74, 0.68, 0.58),
	Color(0.66, 0.56, 0.50), Color(0.82, 0.78, 0.70),
]
## Ground floor height of a shop house, and how deep the arcade (騎樓) runs under it.
const ARC_H := 3.6
const ARC_D := 3.2

## Street-facing edges of a footprint: bit 1 = faces a street, bit 2 = an arcade runs along it.
## Shared by the tile builder (which hides the arcade's outer wall) and the street detail layer.
static func edge_flags(pts: PackedVector2Array, h: float, seed: float, rgrid: Dictionary) -> PackedByteArray:
	var n := pts.size()
	var out := PackedByteArray()
	out.resize(n)
	var cen := Vector2.ZERO
	for p in pts:
		cen += p
	cen /= maxf(1.0, n)
	var sg := wind(pts)
	var arc_ok := h >= 6.0 and h <= 75.0 and seed < 0.9
	for i in n:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		var e := b - a
		var L := e.length()
		if L < 2.5:
			continue
		var wn := Vector2(e.y, -e.x) / L * sg
		var m := (a + b) * 0.5
		var f := 0
		for probe: float in [4.0, 9.0]:
			var q := m + wn * probe
			var cls := _road_at(rgrid, q)
			if cls >= 0:
				f = 1
				if arc_ok and cls >= 1 and cls <= 6 and L >= 3.5:
					f = 3
				break
		out[i] = f
	# bits 4 and 8: the edge before (at this edge's start) or after (at its end) carries an arcade,
	# so this wall's ground floor opens up there too and the walkway runs through
	var res := out.duplicate()
	for i in n:
		if out[(i - 1 + n) % n] & 2:
			res[i] |= 4
		if out[(i + 1) % n] & 2:
			res[i] |= 8
	return res

## The class of a road within reach of q, or -1.
static func _road_at(rgrid: Dictionary, q: Vector2) -> int:
	var gk := Vector2i(floori(q.x / GRID), floori(q.y / GRID))
	if not rgrid.has(gk):
		return -1
	var best := -1
	for sg: Array in rgrid[gk]:
		var a: Vector2 = sg[0]
		var b: Vector2 = sg[1]
		var hw: float = sg[2]
		var ab := b - a
		var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		if (a + ab * t).distance_to(q) < hw + 3.0:
			best = int(sg[3])
			break
	return best

## Road segments binned by the building grid, grown by their width.
static func road_grid(roads: Array) -> Dictionary:
	var g := {}
	for r: Array in roads:
		var c := int(r[0])
		if c > 7:
			continue
		var hw := road_half(c, int(r[1]))
		var pts: PackedVector2Array = r[4]
		for k in range(1, pts.size()):
			var a := pts[k - 1]
			var b := pts[k]
			var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * (hw + 12.0)
			var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * (hw + 12.0)
			for gz_ in range(floori(lo.y / GRID), floori(hi.y / GRID) + 1):
				for gx_ in range(floori(lo.x / GRID), floori(hi.x / GRID) + 1):
					var gk := Vector2i(gx_, gz_)
					if not g.has(gk):
						g[gk] = []
					(g[gk] as Array).append([a, b, hw, c])
	return g

static func building(s: Dictionary, pts: PackedVector2Array, h: float, seed: float, flags := PackedByteArray()) -> void:
	var n := pts.size()
	if n < 3:
		return
	var tint: Color = TINTS[int(seed * 997.0) % TINTS.size()]
	tint.a = seed
	var cen := Vector2.ZERO
	for p in pts:
		cen += p
	cen /= n
	var sg := wind(pts)
	var v: PackedVector3Array = s["v"]
	var nn: PackedVector3Array = s["n"]
	var uv: PackedVector2Array = s["uv"]
	var cc: PackedColorArray = s["c"]
	var u2: PackedVector2Array = s["uv2"]
	var ix: PackedInt32Array = s["i"]
	var perim := 0.0
	for i in n:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		var e := b - a
		var L := e.length()
		if L < 0.05:
			continue
		var wn := Vector2(e.y, -e.x) / L * sg
		var n3 := Vector3(wn.x, 0, wn.y)
		var q := v.size()
		v.append(Vector3(a.x, 0, a.y))
		v.append(Vector3(b.x, 0, b.y))
		v.append(Vector3(b.x, h, b.y))
		v.append(Vector3(a.x, h, a.y))
		# uv2: x = this wall's street flags, y = the building's height (the shader picks details by it)
		# uv2.x packs the flags with the wall's length in decimetres, so the shader can open the
		# ground floor at either end; UV.x runs 0..L along this wall
		var fl := float(int(flags[i]) if i < flags.size() else 0) + 16.0 * roundf(L * 10.0)
		for k in 4:
			nn.append(n3)
			cc.append(tint)
			u2.append(Vector2(fl, h))
		uv.append(Vector2(0.0, 0))
		uv.append(Vector2(L, 0))
		uv.append(Vector2(L, h))
		uv.append(Vector2(0.0, h))
		ix.append_array([q, q + 1, q + 2, q, q + 2, q + 3])
		perim += L
	var tri := Geometry2D.triangulate_polygon(pts)
	if not tri.is_empty():
		var q0 := v.size()
		for p in pts:
			v.append(Vector3(p.x, h, p.y))
			nn.append(Vector3.UP)
			cc.append(tint)
			u2.append(Vector2(0.0, h))
			uv.append(Vector2(p.x, -1.0))
		for t in tri:
			ix.append(q0 + t)
	s["v"] = v
	s["n"] = nn
	s["uv"] = uv
	s["c"] = cc
	s["uv2"] = u2
	s["i"] = ix

static func build(d: Dictionary) -> Dictionary:
	var T := TWData.tile_size()
	var half := T * 0.5
	var out := {}
	# ground from the land mask, merged into runs per row
	var land := _surf()
	var lv := PackedVector3Array()
	var ln := PackedVector3Array()
	var luv := PackedVector2Array()
	var li := PackedInt32Array()
	var mask: PackedByteArray = d["mask"]
	var m := int(TWData.meta.get("mask", 64))
	var cell := T / m
	for j in m:
		var i := 0
		while i < m:
			var bit := j * m + i
			if (mask[bit >> 3] >> (7 - (bit & 7))) & 1 == 1:
				var i0 := i
				while i < m:
					var b2 := j * m + i
					if (mask[b2 >> 3] >> (7 - (b2 & 7))) & 1 == 0:
						break
					i += 1
				var x0 := -half + i0 * cell
				var x1 := -half + i * cell
				var z0 := -half + j * cell
				var z1 := z0 + cell
				var q := lv.size()
				lv.append_array([Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1)])
				for k in 4:
					ln.append(Vector3.UP)
				luv.append_array([Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)])
				li.append_array([q, q + 1, q + 2, q, q + 2, q + 3])
			else:
				i += 1
	land["v"] = lv
	land["n"] = ln
	land["uv"] = luv
	land["i"] = li
	out["land"] = land
	# sidewalks under the roads, then the roads, wider classes on top
	var walk := _surf()
	var road := _surf()
	var lamps := PackedVector3Array()
	var lamp_dirs := PackedVector2Array()
	var sorted_roads: Array = (d["roads"] as Array).duplicate()
	sorted_roads.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) > int(b[0]))
	for r: Array in sorted_roads:
		var c := int(r[0])
		var hw := road_half(c, int(r[1]))
		var pts: PackedVector2Array = r[4]
		if c >= 2 and c <= 5:
			ribbon(walk, pts, hw + 2.8, 0.02, true)
		ribbon(road, pts, hw, 0.035 + (7 - c) * 0.003, false)
		if c >= 2 and c <= 5:
			# street lamps every 36 m on both sides
			var acc := 18.0
			for k in range(1, pts.size()):
				var a := pts[k - 1]
				var b := pts[k]
				var L := a.distance_to(b)
				if L < 0.01:
					continue
				var t := (b - a) / L
				var nr := Vector2(-t.y, t.x)
				while acc < L:
					var p := a + t * acc
					lamps.append(Vector3(p.x + nr.x * (hw + 1.0), 0, p.y + nr.y * (hw + 1.0)))
					lamp_dirs.append(-nr)
					lamps.append(Vector3(p.x - nr.x * (hw + 1.0), 0, p.y - nr.y * (hw + 1.0)))
					lamp_dirs.append(nr)
					acc += 36.0
				acc -= L
	out["walk"] = walk
	out["road"] = road
	# railways: hidden in tunnels, raised on viaducts (the high speed line higher)
	var bed := _surf()
	var steel := _surf()
	var piers := PackedVector3Array()
	for rl: Array in d.get("rails", []):
		if int(rl[2]) == 1:
			continue
		var kind := int(rl[0])
		var y := 0.08
		if int(rl[1]) == 1:
			y = 14.0 if kind == 1 else 10.0
		track(bed, steel, rl[4], y, piers)
	out["bed"] = bed
	out["steel"] = steel
	out["piers"] = piers
	out["lamps"] = lamps
	out["lamp_dirs"] = lamp_dirs
	# buildings, split into pieces for culling, plus a lookup grid
	var pieces := {}
	var grid := {}
	var blds: Array = d["blds"]
	var rgrid := road_grid(d["roads"])
	var fronts: Array = []
	for bi in blds.size():
		var b: Array = blds[bi]
		var pts: PackedVector2Array = b[5]
		var c: Vector2 = b[2]
		var sk := Vector2i(clampi(int((c.x + half) / T * SUB), 0, SUB - 1), clampi(int((c.y + half) / T * SUB), 0, SUB - 1))
		if not pieces.has(sk):
			pieces[sk] = _surf()
		var sd := hash2(c)
		var fl := edge_flags(pts, float(b[0]), sd, rgrid)
		fronts.append(fl)
		building(pieces[sk], pts, float(b[0]), sd, fl)
		var gk := Vector2i(floori(c.x / GRID), floori(c.y / GRID))
		if not grid.has(gk):
			grid[gk] = PackedInt32Array()
		var arr: PackedInt32Array = grid[gk]
		arr.append(bi)
		grid[gk] = arr
	out["pieces"] = pieces
	out["grid"] = grid
	out["fronts"] = fronts
	out["detail"] = TWDetail.build(blds, fronts, T)
	return out
