shader_type spatial;
render_mode cull_disabled;
// Street detail of Taiwanese shop houses (see tw_detail.gd). UV in metres on each face.
// UV2.x = what it is, UV2.y = which face (0 the broad faces, 1 the ends, 2 top / bottom), or for a
// shop front the shop width. COLOR.rgb = paint, COLOR.a = seed.
uniform float window_energy = 2.4;
uniform float wetness = 0.8;

const float SHOP = 1.0;
const float SOFFIT = 2.0;
const float COLUMN = 3.0;
const float VSIGN = 4.0;
const float AC = 5.0;
const float TANK = 6.0;
const float SHED = 7.0;
const float AFLOOR = 8.0;
const float HSIGN = 9.0;
const float GRILLE = 10.0;
const float CONCRETE = 11.0;

varying flat float cat;
varying flat float k2;
varying flat float vseed;

float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float is(float c) { return 1.0 - step(0.5, abs(cat - c)); }
float box(vec2 p, vec2 a, vec2 b) { return step(a.x, p.x) * step(p.x, b.x) * step(a.y, p.y) * step(p.y, b.y); }

// one block of strokes inside q in 0..1: a few horizontals, verticals and a sweep
float strokes(vec2 q, vec2 id, float w) {
	if (q.x < 0.0 || q.x > 1.0 || q.y < 0.0 || q.y > 1.0) { return 0.0; }
	float g = 0.0;
	for (int k = 0; k < 4; k++) {
		float fk = float(k);
		float pos = (fk + 0.5) / 4.0;
		float x0 = h21(id + fk * 3.1 + 1.7) * 0.35;
		float x1 = 0.65 + h21(id + fk * 5.3) * 0.35;
		g = max(g, step(h21(id + fk * 7.31), 0.6) * step(abs(q.y - pos), w) * step(x0, q.x) * step(q.x, x1));
		float y0 = h21(id + fk * 2.9 + 4.4) * 0.35;
		float y1 = 0.65 + h21(id + fk * 6.1 + 2.2) * 0.35;
		g = max(g, step(h21(id.yx + fk * 4.7), 0.42) * step(abs(q.x - pos), w) * step(y0, q.y) * step(q.y, y1));
	}
	float dg = abs(q.x - q.y * mix(0.5, 1.0, h21(id + 9.1)) - 0.2);
	g = max(g, step(h21(id + 11.3), 0.3) * step(dg, w) * step(0.45, q.y));
	return g;
}

// a made-up CJK-looking character in a unit cell: often a radical on the left and a body on the
// right, or a top over a bottom, the way most real characters are built
float glyph(vec2 f, vec2 id) {
	vec2 q = (f - 0.12) / 0.76;
	if (q.x < 0.0 || q.x > 1.0 || q.y < 0.0 || q.y > 1.0) { return 0.0; }
	float kind = h21(id + 21.7);
	float w = 0.05;
	if (kind < 0.45) {
		float split = mix(0.32, 0.45, h21(id + 3.3));
		return max(strokes(vec2(q.x / split, q.y), id + 1.0, w * 1.6), strokes(vec2((q.x - split - 0.06) / (0.94 - split), q.y), id + 2.0, w));
	}
	if (kind < 0.7) {
		return max(strokes(vec2(q.x, (q.y - 0.55) / 0.45), id + 3.0, w * 1.8), strokes(vec2(q.x, q.y / 0.5), id + 4.0, w * 1.6));
	}
	return strokes(q, id, w);
}

void vertex() {
	cat = UV2.x;
	k2 = UV2.y;
	vseed = floor(COLOR.a * 1024.0 + 0.5) / 1024.0;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec2 uv = UV;
	float seed = vseed;
	vec3 paint = COLOR.rgb;
	vec3 alb = paint;
	float rough = 0.8;
	float metal = 0.0;
	vec3 emi = vec3(0.0);
	float wetr = mix(1.0, 0.55, wetness);

	if (is(SHOP) > 0.5) {
		// a row of shops: pillar, then either an open lit front or a rolling shutter, a sign strip on top
		float sw = max(k2, 1.5);
		float sx = mod(uv.x, sw);
		float sid = floor(uv.x / sw);
		float r = h21(vec2(sid, seed * 31.0));
		float pillar = 1.0 - step(0.22, sx) * step(sx, sw - 0.22);
		float open = step(0.32, r);
		float door = step(uv.y, 2.75);
		vec3 tile = vec3(0.78, 0.76, 0.72) * (0.9 + 0.1 * step(0.5, fract(uv.y / 0.1)));
		// inside: a back wall with a few shelves of goods, softly lit, seen through the open front
		float row = floor(uv.y / 0.48);
		float fy = fract(uv.y / 0.48);
		float item_w = mix(0.22, 0.5, h21(vec2(row, sid + 3.0)));
		float ix = floor(sx / item_w);
		float item = step(0.18, fy) * step(fy, 0.85) * step(0.12, fract(sx / item_w)) * step(row, 4.0) * step(0.5, row);
		vec3 ic = vec3(h21(vec2(ix, row) + sid), h21(vec2(ix, row) + sid + 1.3), h21(vec2(ix, row) + sid + 2.7));
		ic = mix(vec3(0.75, 0.72, 0.66), ic, 0.45);
		float in_aa = clamp(1.0 - max(fwidth(sx / item_w), fwidth(uv.y / 0.48)) * 3.0, 0.0, 1.0);
		vec3 back = vec3(0.86, 0.84, 0.8);
		vec3 gc = mix(back, mix(back * 0.8, ic, item), in_aa);
		// the shelf boards themselves
		gc = mix(gc, vec3(0.55, 0.55, 0.56), step(fy, 0.06) * step(0.5, row) * step(row, 4.5));
		vec3 light = mix(vec3(1.0, 0.92, 0.8), vec3(0.88, 0.95, 1.0), step(0.6, h21(vec2(sid, 7.0))));
		vec3 inside = gc * light * (0.55 + 0.45 * smoothstep(0.0, 2.6, uv.y));
		// shutter: ribs every 9 cm
		float rib_aa = clamp(1.0 - fwidth(uv.y / 0.09) * 2.5, 0.0, 1.0);
		vec3 shut = vec3(0.45, 0.46, 0.47) * mix(0.89, 0.78 + 0.22 * step(0.5, fract(uv.y / 0.09)), rib_aa) * (0.85 + 0.15 * h21(vec2(sid, 3.0)));
		vec3 strip = mix(vec3(0.85, 0.15, 0.1), vec3(0.1, 0.35, 0.8), step(0.5, h21(vec2(sid, 5.0))));
		alb = mix(mix(shut, vec3(0.03), open), tile, pillar);
		alb = mix(alb, strip * 0.5, (1.0 - door) * (1.0 - pillar));
		emi = inside * open * door * (1.0 - pillar) * window_energy * 0.42;
		vec2 sg = vec2(sx / 0.7, (uv.y - 2.78) / 0.72);
		float s_aa = clamp(1.6 - max(fwidth(sg.x), fwidth(sg.y)) * 14.0, 0.0, 1.0);
		emi += strip * (1.0 - door) * (1.0 - pillar) * step(0.45, r) * window_energy * 0.5 * mix(0.22, glyph(fract(sg), vec2(floor(sg.x), sid)), s_aa);
		rough = mix(mix(0.4, 0.1, open), 0.5, pillar);
		metal = (1.0 - open) * door * (1.0 - pillar) * 0.55;
	} else if (is(SOFFIT) > 0.5) {
		float sw = max(k2, 1.5);
		alb = vec3(0.82, 0.81, 0.78) * (0.88 + 0.12 * h21(floor(uv * 0.6) + seed));
		vec2 t = vec2(mod(uv.x, sw) - sw * 0.5, uv.y - 1.45);
		float tube = box(t, vec2(-0.6, -0.035), vec2(0.6, 0.035));
		float on = step(0.15, h21(vec2(floor(uv.x / sw), seed * 5.0)));
		emi = vec3(0.9, 0.96, 1.0) * tube * on * 6.0;
		alb = mix(alb, vec3(1.0), tube);
		rough = 0.9;
	} else if (is(COLUMN) > 0.5 || is(CONCRETE) > 0.5) {
		// mosaic tile on the columns, plain painted concrete elsewhere
		float mos = is(COLUMN);
		vec2 m = uv / 0.05;
		float gr = 1.0 - step(0.12, fract(m.x)) * step(0.12, fract(m.y));
		float aa = clamp(1.0 - max(fwidth(m.x), fwidth(m.y)) * 0.8, 0.0, 1.0);
		float tone = 0.9 + 0.1 * h21(floor(m) + seed);
		alb = paint * mix(1.0, mix(1.0, tone * (1.0 - gr * 0.3), aa), mos);
		alb *= mix(0.7, 1.0, smoothstep(0.0, 1.2, uv.y + (1.0 - mos) * 5.0));
		alb *= 0.85 + 0.15 * h21(vec2(floor(uv.x * 2.0), floor(uv.y * 0.7)) + seed);
		rough = mix(0.85, 0.35, mos) * wetr;
	} else if (is(VSIGN) > 0.5 || is(HSIGN) > 0.5) {
		// boards lit from inside: characters in light on a dark board, or dark on a white one
		float vert = is(VSIGN);
		vec2 cs = vert > 0.5 ? vec2(0.9, 0.82) : vec2(0.92, 1.1);
		vec2 g = vert > 0.5 ? vec2(uv.x / cs.x, (uv.y - 0.12) / cs.y) : vec2((uv.x - 0.15) / cs.x, uv.y / cs.y);
		float g_aa = clamp(1.6 - max(fwidth(g.x), fwidth(g.y)) * 14.0, 0.0, 1.0);
		float ch = mix(0.22, glyph(fract(g), floor(g) + seed * 17.0), g_aa) * step(k2, 0.5);
		float edge = 1.0 - box(uv, vec2(0.05), vec2(1e4));
		float light_board = step(0.62, paint.r + paint.g * 0.5) * step(0.55, paint.b);
		vec3 txt = light_board > 0.5 ? mix(vec3(0.8, 0.05, 0.05), vec3(0.05, 0.15, 0.6), step(0.5, seed)) : mix(vec3(1.0, 0.97, 0.9), vec3(1.0, 0.85, 0.2), step(0.6, seed));
		alb = mix(paint, txt, ch);
		float on = step(0.12, fract(seed * 7.0));
		emi = mix(paint * (light_board > 0.5 ? 0.7 : 0.35), txt, ch) * window_energy * 0.55 * on * step(k2, 0.5);
		alb = mix(alb, vec3(0.6), edge * step(k2, 0.5) * 0.0);
		rough = 0.3;
	} else if (is(AC) > 0.5) {
		// a split unit's outdoor box with the round fan grille on its front
		alb = paint * (0.92 + 0.08 * h21(floor(uv * 8.0)));
		vec2 c = uv - vec2(0.48, 0.29);
		float fan = step(length(c), 0.22) * step(0.5, k2 < 0.5 ? 1.0 : 0.0);
		float ring = step(0.5, fract(length(c) / 0.025));
		alb = mix(alb, vec3(0.12) + ring * 0.2, fan);
		alb *= mix(1.0, 0.75, smoothstep(0.25, 0.0, uv.y));    // rust running from the bottom
		rough = 0.55;
	} else if (is(TANK) > 0.5) {
		float steel = step(0.7, paint.r) * step(0.7, paint.b) * step(abs(paint.r - paint.b), 0.05);
		alb = paint * (0.9 + 0.1 * step(0.5, fract(uv.y / 0.35)));
		rough = mix(0.5, 0.28, steel) * wetr;
		metal = steel * 0.85;
	} else if (is(SHED) > 0.5) {
		// corrugated sheet: 76 mm ribs, rust streaks under the roof edge
		float rib = 0.5 + 0.5 * sin(uv.x * 6.2832 / 0.076);
		float aa = clamp(1.0 - fwidth(uv.x / 0.076) * 1.5, 0.0, 1.0);
		alb = paint * mix(0.9, 0.78 + 0.22 * rib, aa);
		float rust = smoothstep(0.6, 0.0, abs(fract(uv.x / 1.7 + seed) - 0.5)) * h21(vec2(floor(uv.x / 1.7), seed)) * smoothstep(0.0, 2.4, uv.y);
		alb = mix(alb, vec3(0.42, 0.24, 0.14), rust * 0.35 * step(k2, 1.5));
		rough = 0.45 * wetr;
		metal = 0.45;
	} else if (is(AFLOOR) > 0.5) {
		vec2 t = uv / 0.3;
		float gr = 1.0 - step(0.04, fract(t.x)) * step(0.04, fract(t.y));
		float aa = clamp(1.0 - max(fwidth(t.x), fwidth(t.y)), 0.0, 1.0);
		alb = mix(vec3(0.55, 0.5, 0.45), vec3(0.62, 0.36, 0.3), step(0.5, fract(seed * 3.0))) * (0.85 + 0.15 * h21(floor(t))) * mix(1.0, 1.0 - gr * 0.35, aa);
		rough = mix(0.6, 0.18, wetness);
	} else if (is(GRILLE) > 0.5) {
		// 鐵窗: square bars every 12 cm, cross bars, a solid sheet over the top
		float bar_aa = clamp(1.0 - fwidth(uv.x / 0.12) * 3.0, 0.0, 1.0);
		if (k2 < 1.5 && bar_aa > 0.05) {
			float bx = step(fract(uv.x / 0.12), 0.17);
			float by = step(fract(uv.y / 0.55), 0.05);
			float fr = 1.0 - box(uv, vec2(0.03), vec2(1e4));
			float bar = max(max(bx, by), fr);
			if (bar < 0.5) { discard; }
		}
		alb = paint * (0.85 + 0.15 * h21(floor(uv * 4.0) + seed));
		// too far to see the bars: the window behind them shows as a darker patch
		alb = mix(alb, vec3(0.08, 0.09, 0.1), (1.0 - step(0.05, bar_aa)) * step(k2, 1.5) * 0.6);
		rough = 0.5 * wetr;
		metal = 0.6;
	}
	ALBEDO = alb;
	ROUGHNESS = rough;
	METALLIC = metal;
	EMISSION = emi;
}
