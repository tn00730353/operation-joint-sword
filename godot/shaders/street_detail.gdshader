shader_type spatial;
render_mode cull_disabled;
// Street detail of Taiwanese shop houses (see tw_detail.gd). UV in metres on each face.
// UV2.x = what it is, UV2.y = which face (0 the broad faces, 1 the ends, 2 top / bottom), or for a
// shop front the shop width. COLOR.rgb = paint, COLOR.a = seed.
uniform float window_energy = 2.4;
uniform float wetness = 0.8;
uniform float arc_light = 1.0;   // 1 at night: the arcade tubes light the walkway under them
// real shop names: 64 words, 8 cells of 128 px each, two words to a row of the sheet
uniform sampler2D sign_atlas : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform float word_len[64];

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

// ink of word wi on a sign: along = distance along the lettering, side = across it, span and
// across are the sign's size; the word is centred and its characters kept square
float word_ink(float along, float side, float span, float across, float wi) {
	float n = max(word_len[int(wi)], 1.0);
	float cs = min(across * 0.82, span * 0.94 / n);
	float t = (along - (span - cs * n) * 0.5) / cs;
	vec2 q = vec2(fract(t), (side - (across - cs) * 0.5) / cs);
	float ci = floor(t);
	vec2 base = vec2((mod(wi, 2.0) * 8.0 + ci) / 16.0, floor(wi / 2.0) / 32.0);
	vec2 auv = base + vec2(q.x / 16.0, (1.0 - q.y) / 32.0);
	vec2 tc = vec2(t / 16.0, -q.y / 32.0);
	float inside_w = step(0.0, t) * step(t, n) * step(0.0, q.y) * step(q.y, 1.0);
	return textureGrad(sign_atlas, auv, dFdx(tc), dFdy(tc)).r * inside_w;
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
		float swi = floor(h21(vec2(sid, seed * 13.0 + 2.0)) * 64.0);
		float sink = word_ink(sx - 0.22, uv.y - 2.78, sw - 0.44, 0.72, swi);
		emi += strip * (1.0 - door) * (1.0 - pillar) * step(0.45, r) * window_energy * 0.5 * mix(0.25, 2.2, sink);
		rough = mix(mix(0.4, 0.1, open), 0.5, pillar);
		// pillars and closed shutters catch the arcade tubes too
		emi += alb * vec3(0.9, 0.95, 1.0) * arc_light * 0.3 * max(pillar, 1.0 - open) * door;
		metal = (1.0 - open) * door * (1.0 - pillar) * 0.55;
	} else if (is(SOFFIT) > 0.5) {
		float sw = max(k2, 1.5);
		alb = vec3(0.82, 0.81, 0.78) * (0.88 + 0.12 * h21(floor(uv * 0.6) + seed));
		vec2 t = vec2(mod(uv.x, sw) - sw * 0.5, uv.y - 1.45);
		float tube = box(t, vec2(-0.6, -0.035), vec2(0.6, 0.035));
		float on = step(0.15, h21(vec2(floor(uv.x / sw), seed * 5.0)));
		emi = vec3(0.9, 0.96, 1.0) * tube * on * 6.0;
		// the lit floor below throws a little light back up onto the ceiling
		emi += alb * (0.08 + 0.12 * on * exp(-dot(t, t) * 0.25)) * arc_light;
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
		// the arcade tubes light the columns and the beam from inside
		emi = alb * vec3(0.9, 0.95, 1.0) * arc_light * 0.22 * smoothstep(3.6, 1.0, uv.y);
	} else if (is(VSIGN) > 0.5 || is(HSIGN) > 0.5) {
		// boards lit from inside: a shop name in light on a dark board, or dark on a white one
		float vert = is(VSIGN);
		float face = mod(k2, 4.0);
		float span = max(floor(k2 / 4.0 + 0.01) / 10.0, 0.3);
		float wi = floor(fract(seed * 7.31 + 0.17) * 64.0);
		float across = vert > 0.5 ? 0.9 : 1.1;
		// along runs left to right on a board, top to bottom on a tall sign
		float along = vert > 0.5 ? span - uv.y : uv.x;
		float side = vert > 0.5 ? uv.x : uv.y;
		float ch = word_ink(along, side, span, across, wi) * step(face, 0.5);
		float light_board = step(0.62, paint.r + paint.g * 0.5) * step(0.55, paint.b);
		vec3 txt = light_board > 0.5 ? mix(vec3(0.8, 0.05, 0.05), vec3(0.05, 0.15, 0.6), step(0.5, seed)) : mix(vec3(1.0, 0.97, 0.9), vec3(1.0, 0.85, 0.2), step(0.6, seed));
		alb = mix(paint, txt, ch);
		float on = step(0.12, fract(seed * 7.0));
		emi = mix(paint * (light_board > 0.5 ? 0.7 : 0.35), txt, ch) * window_energy * 0.55 * on * step(face, 0.5);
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
		// pools of light under the lit ceiling tubes (the same tubes the soffit draws)
		if (k2 > 1.2) {
			float sid = floor(uv.x / k2);
			float pool = 0.0;
			for (int j = -1; j <= 1; j++) {
				float id = sid + float(j);
				float on = step(0.15, h21(vec2(id, seed * 5.0)));
				vec2 q = vec2(uv.x - (id + 0.5) * k2, uv.y - 1.45);
				q.x = max(abs(q.x) - 0.6, 0.0);
				pool += on / (1.0 + dot(q, q) / 4.8);
			}
			emi = alb * vec3(0.9, 0.95, 1.0) * pool * arc_light * 0.45;
		}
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
