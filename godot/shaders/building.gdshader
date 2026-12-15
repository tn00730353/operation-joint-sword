shader_type spatial;
render_mode cull_back;
// Facade with lit windows worked out from world position, so every building in a MultiMesh looks different.
// INSTANCE_CUSTOM: r = seed, g = lit ratio, b = facade tint, a = style.
uniform vec3 wall_a : source_color = vec3(0.32, 0.31, 0.30);
uniform vec3 wall_b : source_color = vec3(0.55, 0.52, 0.47);
uniform vec3 glass : source_color = vec3(0.05, 0.07, 0.09);
uniform vec3 warm : source_color = vec3(1.0, 0.74, 0.42);
uniform vec3 cool : source_color = vec3(0.70, 0.86, 1.0);
uniform float window_energy = 2.6;
uniform float wetness = 0.8;
instance uniform vec4 alt_custom = vec4(0.0);
varying vec3 wpos;
varying vec3 wnorm;
varying vec4 cust;

float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	cust = INSTANCE_CUSTOM + alt_custom;
}

void fragment() {
	vec3 n = abs(wnorm);
	float roof = step(0.7, n.y);
	vec2 uv = n.x > n.z ? wpos.zy : wpos.xy;
	float floor_h = 3.2;
	float win_w = mix(2.4, 3.6, cust.a);
	vec2 cell = vec2(uv.x / win_w, uv.y / floor_h);
	vec2 id = floor(cell);
	vec2 f = fract(cell);
	float frame = step(0.16, f.x) * step(f.x, 0.84) * step(0.22, f.y) * step(f.y, 0.86);
	float ground_floor = step(wpos.y, 4.0);
	frame *= (1.0 - ground_floor) * (1.0 - roof);
	float r = h21(id + cust.r * 97.0 + (n.x > n.z ? 31.0 : 0.0));
	float lit = step(r, cust.g);
	vec3 wall = mix(wall_a, wall_b, cust.b);
	// streaks of rain grime down the facade
	float grime = 0.75 + 0.25 * h21(vec2(floor(uv.x * 3.0), cust.r));
	wall *= mix(1.0, grime, 1.0 - roof);
	vec3 lc = mix(warm, cool, step(0.7, h21(id.yx + cust.r)));
	float curtain = 0.55 + 0.45 * step(0.5, fract(f.x * 3.0 + h21(id) * 2.0));
	ALBEDO = mix(wall, glass, frame);
	ROUGHNESS = mix(mix(0.85, 0.35, wetness), 0.06, frame);
	METALLIC = frame * 0.4;
	SPECULAR = 0.5 + frame * 0.4;
	EMISSION = lc * lit * frame * window_energy * curtain;
	// shop fronts on the ground floor
	float shop = ground_floor * (1.0 - roof) * step(0.6, wpos.y) * step(wpos.y, 3.4) * step(0.1, fract(uv.x / 6.0)) ;
	float shop_on = step(0.35, h21(vec2(floor(uv.x / 6.0), cust.r * 13.0)));
	vec3 shop_col = mix(vec3(1.0, 0.9, 0.75), vec3(0.6, 0.9, 1.0), h21(vec2(floor(uv.x / 6.0), 3.0)));
	EMISSION += shop_col * shop * shop_on * 1.8;
	ALBEDO = mix(ALBEDO, vec3(0.03), shop * shop_on);
}
