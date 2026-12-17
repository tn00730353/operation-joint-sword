class_name TWDetail
extends RefCounted
## What makes a Taiwanese street read as one up close: the arcade (騎樓) under the shop houses with its
## columns, shop fronts and ceiling tubes, the signboards (horizontal boards and the tall 直立招牌),
## air conditioners and iron window cages (鐵窗) on the lower floors, and on the roofs the parapet,
## water tanks and sheet-metal rooftop additions (頂樓加蓋).
## Built per tile on the worker thread together with the buildings, in 128 m chunks that only draw
## near the camera. Everything is one material; UV2.x says what a face is, UV2.y which face of it.

const DSUB := 16                 # detail chunks per tile side
const VIS := 420.0               # draw distance of a chunk (centre to camera)
const SHOP_W := 3.9              # a typical shop house frontage
const FLOOR := 3.2
const MAX_WIN := 90              # window furniture per building

enum { SHOP = 1, SOFFIT, COLUMN, VSIGN, AC, TANK, SHED, AFLOOR, HSIGN, GRILLE, CONCRETE }

## Sign board colours seen in Kaohsiung: red, deep blue, green, yellow, white, orange, black.
const BOARDS := [
	Color(0.78, 0.08, 0.06), Color(0.06, 0.22, 0.62), Color(0.05, 0.45, 0.22), Color(0.95, 0.75, 0.08),
	Color(0.93, 0.92, 0.88), Color(0.92, 0.42, 0.06), Color(0.08, 0.08, 0.09), Color(0.6, 0.05, 0.3),
]
const SHEETS := [
	Color(0.32, 0.46, 0.62), Color(0.82, 0.82, 0.80), Color(0.55, 0.57, 0.58), Color(0.30, 0.50, 0.38),
	Color(0.55, 0.30, 0.20), Color(0.70, 0.72, 0.74),
]
const TANKS := [Color(0.78, 0.79, 0.80), Color(0.78, 0.79, 0.80), Color(0.16, 0.36, 0.70), Color(0.86, 0.80, 0.62)]
const CAGES := [Color(0.88, 0.88, 0.86), Color(0.62, 0.64, 0.66), Color(0.38, 0.26, 0.20), Color(0.15, 0.30, 0.25)]

static func build(blds: Array, fronts: Array, T: float) -> Dictionary:
	var half := T * 0.5
	var chunks := {}
	for bi in blds.size():
		var b: Array = blds[bi]
		var h := float(b[0])
		if h < 3.0:
			continue
		var c: Vector2 = b[2]
		var dk := Vector2i(clampi(int((c.x + half) / T * DSUB), 0, DSUB - 1), clampi(int((c.y + half) / T * DSUB), 0, DSUB - 1))
		if not chunks.has(dk):
			chunks[dk] = TWMesh._surf()
		var fl: PackedByteArray = fronts[bi] if bi < fronts.size() else PackedByteArray()
		_one(chunks[dk], b, fl)
	return chunks

static func _hash(a: float, b: float, c: float) -> float:
	return fposmod(sin(a * 12.9898 + b * 78.233 + c * 37.719) * 43758.5453, 1.0)

static func _one(s: Dictionary, b: Array, fl: PackedByteArray) -> void:
	var h := float(b[0])
	var c: Vector2 = b[2]
	var pts: PackedVector2Array = b[5]
	var n := pts.size()
	if n < 3:
		return
	var sd := TWMesh.hash2(c)
	var tint: Color = TWMesh.TINTS[int(sd * 997.0) % TWMesh.TINTS.size()]
	var cen := Vector2.ZERO
	for p in pts:
		cen += p
	cen /= n
	var budget := [MAX_WIN]
	for i in n:
		var f := int(fl[i]) if i < fl.size() else 0
		if f & 1 == 0:
			continue
		var a := pts[i]
		var e := pts[(i + 1) % n] - a
		var L := e.length()
		if L < 2.5:
			continue
		var u := e / L
		var wn := Vector2(u.y, -u.x)
		if ((a + e * 0.5) - cen).dot(wn) < 0.0:
			wn = -wn
		var es := sd * 31.0 + float(i) * 1.37
		if f & 2:
			_arcade(s, pts, fl, i, cen, L, u, wn, es, tint)
		if h >= TWMesh.ARC_H + 2.2:
			_signs(s, a, L, u, wn, h, es, f & 2 != 0)
		if h <= 42.0:
			# the first floor over the street carries the shop signs, so no cages or AC units there
			_windows(s, a, L, u, wn, h, sd, es, budget, 2 if h >= TWMesh.ARC_H + 2.2 else 1)
	if h >= 6.0 and h <= 70.0:
		_roof(s, pts, cen, h, sd, tint)

# ---------------------------------------------------------------- the arcade

## The point where this arcade's inner wall meets the wall at vertex index vi, coming from the edge
## direction u at offset D. other_arc says whether that neighbouring edge carries an arcade too.
static func _join(p: Vector2, u: Vector2, wn: Vector2, q: Vector2, ou: Vector2, own: Vector2, other_arc: bool) -> Vector2:
	var D := TWMesh.ARC_D
	var p_in := p - wn * D
	var q_line := q - (own * D if other_arc else Vector2.ZERO)
	var hit: Variant = Geometry2D.line_intersects_line(p_in, u, q_line, ou)
	if hit == null:
		return p_in
	var x: Vector2 = hit
	return x if x.distance_to(p_in) < D * 2.5 else p_in

static func _edge(pts: PackedVector2Array, i: int, cen: Vector2) -> Array:
	var n := pts.size()
	var a := pts[(i + n) % n]
	var e := pts[(i + 1 + n) % n] - a
	var L := maxf(e.length(), 0.001)
	var u := e / L
	var wn := Vector2(u.y, -u.x)
	if ((a + e * 0.5) - cen).dot(wn) < 0.0:
		wn = -wn
	return [a, u, wn]

## The shop-front line of arcade edge i: where its inner wall starts and ends, and whether the
## neighbouring edges carry arcades too. [q0, q1, prev_arc, next_arc]
static func inner_line(pts: PackedVector2Array, fl: PackedByteArray, i: int, cen: Vector2, L: float, u: Vector2, wn: Vector2) -> Array:
	var n := pts.size()
	var a := pts[i]
	var b := a + u * L
	var ip := (i - 1 + n) % n
	var inx := (i + 1) % n
	var pe := _edge(pts, ip, cen)
	var ne := _edge(pts, inx, cen)
	var prev_arc := ip < fl.size() and (int(fl[ip]) & 2) != 0
	var next_arc := inx < fl.size() and (int(fl[inx]) & 2) != 0
	return [_join(a, u, wn, pe[0], pe[1], pe[2], prev_arc), _join(b, u, wn, ne[0], ne[1], ne[2], next_arc), prev_arc, next_arc]

static func _arcade(s: Dictionary, pts: PackedVector2Array, fl: PackedByteArray, i: int, cen: Vector2, L: float, u: Vector2, wn: Vector2, es: float, tint: Color) -> void:
	var H := TWMesh.ARC_H
	var a := pts[i]
	var b := a + u * L
	var il := inner_line(pts, fl, i, cen, L, u, wn)
	var q0: Vector2 = il[0]
	var q1: Vector2 = il[1]
	var next_arc: bool = il[3]
	var slots := maxi(1, int(roundf(L / SHOP_W)))
	var sw := L / float(slots)
	var fy := 0.1
	var col := Color(1, 1, 1, fposmod(es, 1.0))
	# shop fronts on the inner wall
	var li := (q1 - q0).length()
	if li > 0.3:
		_face_pts(s, _v(q0, fy), _v(q1, fy), _v(q1, H), _v(q0, H), Vector3(wn.x, 0, wn.y), Vector2(0, fy), Vector2(li, H), SHOP, sw, col)
	# ceiling, floor and the kerb on the street side
	var along := func(p: Vector2) -> Vector2: return Vector2((p - a).dot(u), (a - p).dot(wn))
	_poly4(s, _v(a, H), _v(b, H), _v(q1, H), _v(q0, H), Vector3.DOWN, [along.call(a), along.call(b), along.call(q1), along.call(q0)], SOFFIT, sw, col)
	_poly4(s, _v(a, fy), _v(b, fy), _v(q1, fy), _v(q0, fy), Vector3.UP, [along.call(a), along.call(b), along.call(q1), along.call(q0)], AFLOOR, sw, col)
	# a point under every other ceiling tube, for the few real down lights near the camera
	if not s.has("lights"):
		s["lights"] = PackedVector3Array()
	var lp: PackedVector3Array = s["lights"]
	for k in range(0, slots, 2):
		var t := (float(k) + 0.5) * sw
		var c := a + u * t - wn * 1.45
		lp.append(Vector3(c.x, H - 0.15, c.y))
	s["lights"] = lp
	_face_pts(s, _v(a, 0), _v(b, 0), _v(b, fy), _v(a, fy), Vector3(wn.x, 0, wn.y), Vector2(0, 0), Vector2(L, fy), AFLOOR, 1.0, col)
	# columns at every shop boundary, the corner shared with a neighbouring arcade only once
	var ct := Color(tint.r, tint.g, tint.b, fposmod(es * 1.7, 1.0))
	var u3 := Vector3(u.x, 0, u.y)
	var w3 := Vector3(wn.x, 0, wn.y)
	for t: float in column_ts(L, next_arc):
		var p := column_at(a, u, wn, t)
		_box(s, Vector3(p.x, 0.0, p.y), u3, w3, 0.27, 0.27, 0.0, H, COLUMN, ct)
	# the beam over the arcade opening
	var m := a + u * (L * 0.5) - wn * 0.16
	_box(s, Vector3(m.x, 0.0, m.y), u3, w3, L * 0.5, 0.16, H - 0.42, H, CONCRETE, ct, false, true)

## Where the arcade column at distance t along the edge stands (its centre).
static func column_at(a: Vector2, u: Vector2, wn: Vector2, t: float) -> Vector2:
	return a + u * t - wn * 0.28

## The distances along an arcade edge where its columns stand.
static func column_ts(L: float, next_arc: bool) -> PackedFloat32Array:
	var slots := maxi(1, int(roundf(L / SHOP_W)))
	var sw := L / float(slots)
	var out := PackedFloat32Array()
	for k in slots + 1:
		if k == slots and next_arc:
			continue
		out.append(clampf(float(k) * sw, 0.28, L - 0.28))
	return out

# ---------------------------------------------------------------- signs

static func _signs(s: Dictionary, a: Vector2, L: float, u: Vector2, wn: Vector2, h: float, es: float, arc: bool) -> void:
	var H := TWMesh.ARC_H
	var slots := maxi(1, int(roundf(L / SHOP_W)))
	var sw := L / float(slots)
	var u3 := Vector3(u.x, 0, u.y)
	var w3 := Vector3(wn.x, 0, wn.y)
	for k in slots:
		var r := _hash(es, float(k), 1.0)
		var bc: Color = BOARDS[int(_hash(es, float(k), 2.0) * 97.0) % BOARDS.size()]
		bc.a = _hash(es, float(k), 3.0)
		# a horizontal board over the shop
		if r < 0.78 and sw > 1.6:
			var bh := 1.1
			var y0 := H + 0.12
			var m := a + u * (sw * (float(k) + 0.5)) + wn * 0.1
			_box(s, Vector3(m.x, 0, m.y), u3, w3, sw * 0.5 - 0.12, 0.09, y0, y0 + bh, HSIGN, bc, true, false, _span(sw - 0.24))
		# a tall sign standing out from the wall at the shop's edge
		if h >= 8.0 and _hash(es, float(k), 4.0) < 0.42:
			var top := minf(h - 0.8, H + 1.6 + 3.0 + _hash(es, float(k), 5.0) * 6.0)
			var y0 := H + 1.45
			if top - y0 < 2.0:
				continue
			var vc: Color = BOARDS[int(_hash(es, float(k), 6.0) * 89.0) % BOARDS.size()]
			vc.a = _hash(es, float(k), 7.0)
			var t := float(k) * sw + 0.35
			var m := a + u * t + wn * 0.6
			_box(s, Vector3(m.x, 0, m.y), w3, u3, 0.45, 0.11, y0, top, VSIGN, vc, true, false, _span(top - y0))
			# the bracket that holds it to the wall
			var br := a + u * t + wn * 0.09
			_box(s, Vector3(br.x, 0, br.y), w3, u3, 0.09, 0.03, y0 - 0.06, top + 0.06, CONCRETE, Color(0.25, 0.25, 0.26, 0.5))

# ---------------------------------------------------------------- windows

## Iron window cages and air conditioners, placed on the same window grid the facade shader draws.
static func _windows(s: Dictionary, a: Vector2, L: float, u: Vector2, wn: Vector2, h: float, sd: float, es: float, budget: Array, fy0 := 1) -> void:
	var win_w := lerpf(2.2, 3.4, fposmod(sd * 7.0, 1.0))
	var nx := int(L / win_w)
	var ny := int(h / FLOOR)
	var u3 := Vector3(u.x, 0, u.y)
	var w3 := Vector3(wn.x, 0, wn.y)
	var cage_c: Color = CAGES[int(sd * 53.0) % CAGES.size()]
	for fy in range(fy0, mini(ny, 9)):
		for ix in nx:
			if int(budget[0]) <= 0:
				return
			var r := _hash(es, float(ix), float(fy) * 1.3)
			var cx := (float(ix) + 0.5) * win_w
			var y0 := float(fy) * FLOOR
			if r < 0.34 and fy <= 6:
				# a cage over the window, 0.68 of the cell wide like the frame under it
				budget[0] = int(budget[0]) - 1
				var hw := win_w * 0.36
				var m := a + u * cx + wn * 0.2
				var cc := cage_c
				cc.a = _hash(es, float(ix), float(fy) + 9.0)
				_box(s, Vector3(m.x, 0, m.y), u3, w3, hw, 0.2, y0 + 0.62, y0 + 2.9, GRILLE, cc, true, true)
			elif r < 0.58:
				budget[0] = int(budget[0]) - 1
				var off := (_hash(es, float(ix), float(fy) + 3.0) - 0.5) * win_w * 0.35
				var m := a + u * (cx + off) + wn * 0.17
				var ac := Color(0.83, 0.83, 0.79, _hash(es, float(ix), float(fy) + 5.0))
				_box(s, Vector3(m.x, 0, m.y), u3, w3, 0.42, 0.16, y0 + 0.08, y0 + 0.66, AC, ac, true, true)

# ---------------------------------------------------------------- roofs

static func _roof(s: Dictionary, pts: PackedVector2Array, cen: Vector2, h: float, sd: float, tint: Color) -> void:
	var n := pts.size()
	# the parapet (女兒牆), its outer face flush with the walls
	var pc := Color(tint.r * 0.92, tint.g * 0.92, tint.b * 0.92, fposmod(sd * 5.0, 1.0))
	var ph := 0.95
	var longest := 0
	var best := 0.0
	for i in n:
		var a := pts[i]
		var e := pts[(i + 1) % n] - a
		var L := e.length()
		if L > best:
			best = L
			longest = i
		if L < 0.6:
			continue
		var u := e / L
		var wn := Vector2(u.y, -u.x)
		if ((a + e * 0.5) - cen).dot(wn) < 0.0:
			wn = -wn
		var m := a + e * 0.5 - wn * 0.09
		_box(s, Vector3(m.x, 0, m.y), Vector3(u.x, 0, u.y), Vector3(wn.x, 0, wn.y), L * 0.5 + 0.09, 0.09, h, h + ph, CONCRETE, pc, true, false)
	# frame of the roof along its longest wall
	var a0 := pts[longest]
	var ue := (pts[(longest + 1) % n] - a0).normalized()
	var ve := Vector2(-ue.y, ue.x)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in pts:
		var q := Vector2((p - cen).dot(ue), (p - cen).dot(ve))
		lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y))
		hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
	var ext := hi - lo
	if ext.x < 3.0 or ext.y < 3.0:
		return
	var u3 := Vector3(ue.x, 0, ue.y)
	var v3 := Vector3(ve.x, 0, ve.y)
	var top := h
	var r := fposmod(sd * 17.0, 1.0)
	var tank_base := Vector2.ZERO
	# 頂樓加蓋: a sheet-metal room over part of the roof on the low walk-ups
	if h <= 36.0 and r < 0.55 and ext.x > 5.0 and ext.y > 4.0:
		var fx := lerpf(0.45, 0.8, fposmod(sd * 23.0, 1.0))
		var fz := lerpf(0.5, 0.85, fposmod(sd * 29.0, 1.0))
		var sx := (ext.x - 1.2) * fx
		var sz := (ext.y - 1.2) * fz
		var cxl := lerpf(lo.x + 0.6 + sx * 0.5, hi.x - 0.6 - sx * 0.5, fposmod(sd * 41.0, 1.0))
		var czl := lerpf(lo.y + 0.6 + sz * 0.5, hi.y - 0.6 - sz * 0.5, fposmod(sd * 43.0, 1.0))
		var sc := cen + ue * cxl + ve * czl
		if Geometry2D.is_point_in_polygon(sc, pts):
			var shc: Color = SHEETS[int(sd * 61.0) % SHEETS.size()]
			shc.a = fposmod(sd * 3.0, 1.0)
			_box(s, Vector3(sc.x, 0, sc.y), u3, v3, sx * 0.5, sz * 0.5, h, h + 2.6, SHED, shc, true, false)
			top = h + 2.6
			tank_base = sc
	# water tanks, on the shed if there is one
	var nt := 1 + int(fposmod(sd * 71.0, 1.0) * 2.6)
	for k in nt:
		var tp := tank_base
		if tank_base == Vector2.ZERO:
			tp = cen + ue * lerpf(lo.x + 1.2, hi.x - 1.2, _hash(sd, float(k), 1.0)) + ve * lerpf(lo.y + 1.2, hi.y - 1.2, _hash(sd, float(k), 2.0))
			if not Geometry2D.is_point_in_polygon(tp, pts):
				continue
		else:
			tp += ue * (float(k) - float(nt - 1) * 0.5) * 1.5
		var tc: Color = TANKS[int(_hash(sd, float(k), 3.0) * 37.0) % TANKS.size()]
		tc.a = _hash(sd, float(k), 4.0)
		var rad := lerpf(0.5, 0.68, _hash(sd, float(k), 5.0))
		_box(s, Vector3(tp.x, 0, tp.y), u3, v3, rad * 0.9, rad * 0.9, top, top + 0.45, CONCRETE, Color(0.5, 0.5, 0.49, 0.3), true, false)
		_cyl(s, Vector3(tp.x, top + 0.45, tp.y), rad, lerpf(1.0, 1.45, _hash(sd, float(k), 6.0)), TANK, tc)

# ---------------------------------------------------------------- geometry

static func _v(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)

static func _put(s: Dictionary, ps: Array, n: Vector3, uvs: Array, cat: int, k2: float, col: Color) -> void:
	var v: PackedVector3Array = s["v"]
	var nn: PackedVector3Array = s["n"]
	var uv: PackedVector2Array = s["uv"]
	var u2: PackedVector2Array = s["uv2"]
	var cc: PackedColorArray = s["c"]
	var ix: PackedInt32Array = s["i"]
	var q := v.size()
	for j in 4:
		v.append(ps[j])
		nn.append(n)
		uv.append(uvs[j])
		u2.append(Vector2(float(cat), k2))
		cc.append(col)
	# Godot's front faces are the clockwise ones seen from outside
	ix.append_array([q, q + 2, q + 1, q, q + 3, q + 2])
	s["v"] = v
	s["n"] = nn
	s["uv"] = uv
	s["uv2"] = u2
	s["c"] = cc
	s["i"] = ix

## A quad a b c d counter-clockwise seen from the side n points to.
static func _face_pts(s: Dictionary, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, uv0: Vector2, uv1: Vector2, cat: int, k2: float, col: Color) -> void:
	# UV.x should run to the right as seen from outside, or lettering on the face reads mirrored
	if absf(n.y) < 0.5 and (b - a).dot(Vector3.UP.cross(n)) < 0.0:
		var t := uv0.x
		uv0.x = uv1.x
		uv1.x = t
	if (b - a).cross(d - a).dot(n) < 0.0:
		_put(s, [b, a, d, c], n, [Vector2(uv1.x, uv0.y), uv0, Vector2(uv0.x, uv1.y), uv1], cat, k2, col)
	else:
		_put(s, [a, b, c, d], n, [uv0, Vector2(uv1.x, uv0.y), uv1, Vector2(uv0.x, uv1.y)], cat, k2, col)

## Any flat four-sided patch facing n, with its own UVs.
static func _poly4(s: Dictionary, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, uvs: Array, cat: int, k2: float, col: Color) -> void:
	if (b - a).cross(d - a).dot(n) < 0.0:
		_put(s, [d, c, b, a], n, [uvs[3], uvs[2], uvs[1], uvs[0]], cat, k2, col)
	else:
		_put(s, [a, b, c, d], n, uvs, cat, k2, col)

## Real shop names on the signs: the baked word sheet and each word's length.
static func setup_signs(m: ShaderMaterial) -> void:
	m.set_shader_parameter("sign_atlas", load("res://assets/signs/sign_atlas.png"))
	var f := FileAccess.open("res://assets/signs/sign_words.json", FileAccess.READ)
	var lens := PackedFloat32Array()
	lens.resize(64)
	if f:
		var d = JSON.parse_string(f.get_as_text())
		if d is Dictionary:
			var l: Array = d.get("len", [])
			for i in mini(64, l.size()):
				lens[i] = float(l[i])
	m.set_shader_parameter("word_len", lens)

## A sign's length along its lettering, packed above the face index (the shader centres the word).
static func _span(len_m: float) -> float:
	return 4.0 * roundf(len_m * 10.0)

## One face of a box: centre C, outward normal nrm, right vector r, half sizes.
static func _face(s: Dictionary, C: Vector3, nrm: Vector3, r: Vector3, hw: float, hh: float, cat: int, k2: float, col: Color) -> void:
	var up := nrm.cross(r)
	var a := C - r * hw - up * hh
	var b := C + r * hw - up * hh
	var c := C + r * hw + up * hh
	var d := C - r * hw + up * hh
	_put(s, [a, b, c, d], nrm, [Vector2(0, 0), Vector2(hw * 2.0, 0), Vector2(hw * 2.0, hh * 2.0), Vector2(0, hh * 2.0)], cat, k2, col)

## A box standing on base (x, z), u and w horizontal unit axes, hl and hd half sizes along them.
## Its faces along +-w are face 0, along +-u face 1, top and bottom face 2.
static func _box(s: Dictionary, base: Vector3, u: Vector3, w: Vector3, hl: float, hd: float, y0: float, y1: float, cat: int, col: Color, top := true, bottom := false, k2base := 0.0) -> void:
	var ym := (y0 + y1) * 0.5
	var hh := (y1 - y0) * 0.5
	var C := Vector3(base.x, ym, base.z)
	_face(s, C + w * hd, w, Vector3.UP.cross(w), hl, hh, cat, k2base, col)
	_face(s, C - w * hd, -w, Vector3.UP.cross(-w), hl, hh, cat, k2base, col)
	_face(s, C + u * hl, u, Vector3.UP.cross(u), hd, hh, cat, k2base + 1.0, col)
	_face(s, C - u * hl, -u, Vector3.UP.cross(-u), hd, hh, cat, k2base + 1.0, col)
	if top:
		_face(s, Vector3(base.x, y1, base.z), Vector3.UP, u, hl, hd, cat, k2base + 2.0, col)
	if bottom:
		_face(s, Vector3(base.x, y0, base.z), Vector3.DOWN, u, hl, hd, cat, k2base + 2.0, col)

## A standing cylinder with a lid, ten sides.
static func _cyl(s: Dictionary, base: Vector3, r: float, h: float, cat: int, col: Color) -> void:
	var seg := 10
	for k in seg:
		var a0 := TAU * float(k) / seg
		var a1 := TAU * float(k + 1) / seg
		var p0 := base + Vector3(cos(a0), 0, sin(a0)) * r
		var p1 := base + Vector3(cos(a1), 0, sin(a1)) * r
		var nm := Vector3(cos((a0 + a1) * 0.5), 0, sin((a0 + a1) * 0.5))
		var arc := r * TAU / seg
		_face_pts(s, p0, p1, p1 + Vector3.UP * h, p0 + Vector3.UP * h, nm, Vector2(arc * k, 0), Vector2(arc * (k + 1), h), cat, 0.0, col)
		var t := base + Vector3.UP * (h + r * 0.18)
		_poly4(s, p0 + Vector3.UP * h, p1 + Vector3.UP * h, t, t, Vector3.UP, [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)], cat, 2.0, col)
