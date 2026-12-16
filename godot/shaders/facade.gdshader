shader_type spatial;
render_mode cull_disabled;
// Facades for real building footprints. UV.x runs along the walls in metres, UV.y is height in metres.
// COLOR: rgb = facade tint, a = seed. Roofs have UV.y < 0.
uniform vec3 glass : source_color = vec3(0.05, 0.07, 0.09);
uniform vec3 warm : source_color = vec3(1.0, 0.74, 0.42);
uniform vec3 cool : source_color = vec3(0.70, 0.86, 1.0);
uniform float window_energy = 2.4;
uniform float lit_ratio = 0.45;
uniform float wetness = 0.8;
// the building the player is inside is cut away so the interior shows
uniform vec4 hide_box = vec4(0.0, 0.0, -1.0, -1.0);   // centre x, z, half x, half z
uniform float hide_yaw = 0.0;
varying vec3 wpos;
varying vec3 wnorm;

float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	if (hide_box.z > 0.0) {
		vec2 d = wpos.xz - hide_box.xy;
		float c = cos(hide_yaw), s = sin(hide_yaw);
		vec2 l = vec2(d.x * c + d.y * s, -d.x * s + d.y * c);
		if (abs(l.x) < hide_box.z + 0.4 && abs(l.y) < hide_box.w + 0.4) { discard; }
	}
	float seed = COLOR.a;
	vec3 wall = COLOR.rgb;
	float roof = step(UV.y, -0.5);
	float floor_h = 3.2;
	float win_w = mix(2.2, 3.4, fract(seed * 7.0));
	vec2 cell = vec2(UV.x / win_w, UV.y / floor_h);
	vec2 id = floor(cell);
	vec2 f = fract(cell);
	float frame = step(0.16, f.x) * step(f.x, 0.84) * step(0.24, f.y) * step(f.y, 0.86);
	float ground_floor = step(UV.y, 3.8);
	frame *= (1.0 - ground_floor) * (1.0 - roof);
	// far away the window grid turns into an even average, so it doesn't shimmer
	float aa = clamp(1.6 - max(fwidth(cell.x), fwidth(cell.y)) * 3.0, 0.0, 1.0);
	frame = mix(0.42 * (1.0 - ground_floor) * (1.0 - roof), frame, aa);
	float r = h21(id + seed * 97.0);
	float lit = mix(lit_ratio * 0.55, step(r, lit_ratio * (0.5 + fract(seed * 13.0))), aa);
	float grime = 0.78 + 0.22 * h21(vec2(floor(UV.x * 2.0), seed));
	wall *= mix(1.0, grime, 1.0 - roof);
	vec3 roof_col = vec3(0.22, 0.22, 0.21) * (0.8 + 0.4 * fract(seed * 31.0));
	vec3 lc = mix(warm, cool, step(0.7, h21(id.yx + seed)));
	float curtain = mix(0.78, 0.55 + 0.45 * step(0.5, fract(f.x * 3.0 + h21(id) * 2.0)), aa);
	vec3 base = mix(wall, roof_col, roof);
	ALBEDO = mix(base, glass, frame);
	ROUGHNESS = mix(mix(0.85, 0.35, wetness), 0.06, frame);
	METALLIC = frame * 0.35;
	SPECULAR = 0.5 + frame * 0.4;
	EMISSION = lc * lit * frame * window_energy * curtain;
	// shop fronts and arcade (騎樓) openings on the ground floor
	float shop = ground_floor * (1.0 - roof) * step(0.5, UV.y) * step(UV.y, 3.3) * step(0.08, fract(UV.x / 5.0));
	float shop_on = step(0.3, h21(vec2(floor(UV.x / 5.0), seed * 13.0)));
	vec3 shop_col = mix(vec3(1.0, 0.9, 0.75), vec3(0.6, 0.9, 1.0), h21(vec2(floor(UV.x / 5.0), 3.0)));
	// the inside of the shop: lit shelves and a counter, dimmer than the glass edge
	float shelf = step(0.5, fract(UV.y / 0.55)) * 0.35 + 0.45;
	EMISSION += shop_col * shop * shop_on * shelf * window_energy * 0.32;
	ALBEDO = mix(ALBEDO, vec3(0.05, 0.05, 0.055), shop * shop_on);
	// signboards above the shops
	float sign = ground_floor * (1.0 - roof) * step(3.35, UV.y) * step(UV.y, 3.75) * shop_on;
	vec3 sign_col = mix(vec3(0.9, 0.2, 0.15), vec3(0.15, 0.5, 0.95), h21(vec2(floor(UV.x / 5.0), seed)));
	EMISSION += sign_col * sign * window_energy * 0.45;
}
