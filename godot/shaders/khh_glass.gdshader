shader_type spatial;
render_mode cull_disabled;
// Curtain wall of the Kaohsiung station halls: reflective blue-green glass held in thin white mullions,
// with the warm hall lights showing through.
uniform float glow = 0.25;
varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = VERTEX;
	wn = NORMAL;
}

float h21(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float along = abs(wn.x) > abs(wn.z) ? wp.z : wp.x;
	vec2 g = vec2(along / 1.8, wp.y / 3.6);
	vec2 f = abs(fract(g) - 0.5);
	float mul = step(0.47, f.x) + step(0.48, f.y);
	mul = clamp(mul, 0.0, 1.0);
	float pane = h21(floor(g));
	vec3 glass = mix(vec3(0.16, 0.24, 0.27), vec3(0.24, 0.33, 0.36), pane);
	ALBEDO = mix(glass, vec3(0.88, 0.89, 0.9), mul);
	METALLIC = mix(0.85, 0.2, mul);
	ROUGHNESS = mix(0.06, 0.4, mul);
	// a lit hall behind the glass, brighter low down where the shops and gates are
	float inside = (1.0 - mul) * glow * (0.6 + 0.4 * step(pane, 0.75)) * smoothstep(14.0, 2.0, wp.y);
	EMISSION = vec3(1.0, 0.9, 0.74) * inside;
}
