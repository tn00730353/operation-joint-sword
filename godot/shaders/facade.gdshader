shader_type spatial;
render_mode cull_disabled;
// Facades for real building footprints. UV.x runs along each wall in metres from its start, UV.y is
// height in metres. COLOR: rgb = facade tint, a = seed. Roofs have UV.y < 0.
// UV2.x packs the wall's street flags (low 4 bits: 1 faces a street, 2 arcade along it, 4 / 8 an
// arcade at its start / end) with its length in decimetres (the rest, times 16). UV2.y = height.
uniform vec3 glass : source_color = vec3(0.05, 0.07, 0.09);
uniform vec3 warm : source_color = vec3(1.0, 0.74, 0.42);
uniform vec3 cool : source_color = vec3(0.70, 0.86, 1.0);
uniform float window_energy = 2.4;
uniform float lit_ratio = 0.45;
uniform float wetness = 0.8;
// inside this distance the street detail layer builds the arcade, so the outer ground floor opens
uniform float detail_r = 300.0;
uniform float arc_h = 3.6;
uniform float arc_d = 3.2;
// the building the player is inside is cut away so the interior shows
uniform vec4 hide_box = vec4(0.0, 0.0, -1.0, -1.0);   // centre x, z, half x, half z
uniform float hide_yaw = 0.0;
varying vec3 wpos;
varying vec3 wnorm;
// flat: these are per wall, and interpolating them lets the hashes below shimmer per pixel
varying flat float flags;
varying flat float wall_len;
varying flat float bh;
varying flat float vseed;

float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float bitf(float f, float b) { return mod(floor(f / b), 2.0); }

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	flags = mod(UV2.x, 16.0);
	wall_len = floor(UV2.x / 16.0 + 0.01) / 10.0;
	bh = UV2.y;
	vseed = floor(COLOR.a * 1024.0 + 0.5) / 1024.0;
}

void fragment() {
	if (hide_box.z > 0.0) {
		vec2 d = wpos.xz - hide_box.xy;
		float c = cos(hide_yaw), s = sin(hide_yaw);
		vec2 l = vec2(d.x * c + d.y * s, -d.x * s + d.y * c);
		if (abs(l.x) < hide_box.z + 0.4 && abs(l.y) < hide_box.w + 0.4) { discard; }
	}
	float roof = step(UV.y, -0.5);
	float street = bitf(flags, 1.0) * (1.0 - roof);
	float arc = bitf(flags, 2.0);
	// open the ground floor where the detail layer has the arcade
	if (roof < 0.5 && UV.y < arc_h && distance(wpos, CAMERA_POSITION_WORLD) < detail_r) {
		if (arc > 0.5) { discard; }
		if (bitf(flags, 4.0) > 0.5 && UV.x < arc_d) { discard; }
		if (bitf(flags, 8.0) > 0.5 && UV.x > wall_len - arc_d) { discard; }
	}
	float seed = vseed;
	vec3 wall = COLOR.rgb;
	float floor_h = 3.2;
	float win_w = mix(2.2, 3.4, fract(seed * 7.0));
	vec2 cell = vec2(UV.x / win_w, UV.y / floor_h);
	vec2 id = floor(cell);
	vec2 f = fract(cell);
	float aa = clamp(1.6 - max(fwidth(cell.x), fwidth(cell.y)) * 3.0, 0.0, 1.0);
	float ground_floor = step(UV.y, 3.8) * street;
	// towers get ribbon windows, walk-ups the classic aluminium sliding windows
	float tower = step(45.0, bh);
	float fx0 = mix(0.16, 0.04, tower);
	float fx1 = mix(0.84, 0.96, tower);
	float frame = step(fx0, f.x) * step(f.x, fx1) * step(0.24, f.y) * step(f.y, 0.86);
	frame *= (1.0 - ground_floor) * (1.0 - roof);
	// the frame and the bar between the two sliding panes
	float alu = frame * (1.0 - step(fx0 + 0.025, f.x) * step(f.x, fx1 - 0.025) * step(0.26, f.y) * step(f.y, 0.84));
	alu = max(alu, frame * step(abs(f.x - 0.5), 0.012) * (1.0 - tower));
	alu *= aa;
	float pane = frame * (1.0 - alu);
	// far away the window grid turns into an even average, so it doesn't shimmer
	float pane_avg = mix(0.42, 0.62, tower) * (1.0 - ground_floor) * (1.0 - roof);
	pane = mix(pane_avg, pane, aa);
	float r = h21(id + seed * 97.0);
	float lit = mix(lit_ratio * 0.55, step(r, lit_ratio * (0.5 + fract(seed * 13.0))), aa);
	// 二丁掛 tiles: 227 x 60 mm, staggered, with light grout
	vec2 tl = vec2(UV.x / 0.235, UV.y / 0.068);
	tl.x += 0.5 * mod(floor(tl.y), 2.0);
	vec2 tf = fract(tl);
	float grout = 1.0 - step(0.06, tf.x) * step(tf.x, 0.97) * step(0.1, tf.y) * step(tf.y, 0.92);
	float tile_aa = clamp(1.0 - max(fwidth(tl.x), fwidth(tl.y)) * 6.0, 0.0, 1.0);
	float tvar = 0.0;
	float ttone = mix(0.97, (0.95 + tvar) * (1.0 - grout * 0.12), tile_aa * (1.0 - tower * 0.6));
	// rain and dirt run down from each window sill
	float streak = smoothstep(0.24, 0.0, f.y) * (0.6 + 0.4 * h21(vec2(floor(UV.x * 2.0), id.y + seed))) * aa;
	streak *= step(fx0, f.x) * step(f.x, fx1) * (1.0 - roof) * step(4.0, UV.y);
	float grime = 0.88 + 0.12 * h21(vec2(floor(UV.x * 0.5), seed));
	float base_dirt = mix(0.72, 1.0, smoothstep(0.0, 2.5, UV.y));
	wall *= ttone * mix(1.0, grime, 1.0 - roof) * (1.0 - streak * 0.28) * mix(1.0, base_dirt, 1.0 - roof);
	vec3 roof_col = vec3(0.24, 0.23, 0.22) * (0.8 + 0.4 * fract(seed * 31.0));
	vec3 lc = mix(warm, cool, step(0.7, h21(id.yx + seed)));
	float curtain = mix(0.78, 0.55 + 0.45 * step(0.5, fract(f.x * 3.0 + h21(id) * 2.0)), aa);
	vec3 base = mix(wall, roof_col, roof);
	vec3 alu_col = vec3(0.62, 0.63, 0.62);
	ALBEDO = mix(mix(base, glass, pane), alu_col, alu);
	ROUGHNESS = mix(mix(mix(0.82, 0.42, wetness), 0.06, pane), 0.35, alu);
	METALLIC = pane * 0.3 + alu * 0.6;
	SPECULAR = 0.5 + pane * 0.4;
	EMISSION = lc * lit * pane * window_energy * curtain;
	// shop fronts on the ground floor of street walls (the arcade ones are geometry up close)
	float sw = 3.9;
	float shop = ground_floor * step(0.4, UV.y) * step(UV.y, 3.1) * step(0.07, fract(UV.x / sw));
	float shop_on = step(0.3, h21(vec2(floor(UV.x / sw), seed * 13.0)));
	vec3 shop_col = mix(vec3(1.0, 0.9, 0.75), vec3(0.75, 0.92, 1.0), h21(vec2(floor(UV.x / sw), 3.0)));
	float shelf = mix(0.62, step(0.5, fract(UV.y / 0.55)) * 0.35 + 0.45, clamp(1.0 - fwidth(UV.y / 0.55) * 3.0, 0.0, 1.0));
	EMISSION += shop_col * shop * shop_on * shelf * window_energy * 0.32;
	// closed shops: the rolling steel shutter (鐵捲門)
	float shutter = shop * (1.0 - shop_on);
	ALBEDO = mix(ALBEDO, vec3(0.05, 0.05, 0.055), shop * shop_on);
	float rib_aa = clamp(1.0 - fwidth(UV.y / 0.09) * 2.5, 0.0, 1.0);
	ALBEDO = mix(ALBEDO, vec3(0.42, 0.43, 0.44) * mix(0.9, 0.8 + 0.2 * step(0.5, fract(UV.y / 0.09)), rib_aa), shutter);
	METALLIC = mix(METALLIC, 0.5, shutter);
	ROUGHNESS = mix(ROUGHNESS, 0.45, shutter);
	// a strip of signboard over each shop
	float sign = ground_floor * step(3.2, UV.y) * step(UV.y, 3.72) * shop_on;
	vec3 sign_col = mix(vec3(0.9, 0.2, 0.15), vec3(0.15, 0.5, 0.95), h21(vec2(floor(UV.x / sw), seed)));
	EMISSION += sign_col * sign * window_energy * 0.45;
}
