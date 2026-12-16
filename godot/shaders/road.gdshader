shader_type spatial;
render_mode cull_disabled;
// Road ribbons from OpenStreetMap. UV.x = metres from the centre line (signed), UV.y = metres along,
// UV2.x = half width, UV2.y = 1 for a sidewalk ribbon.
uniform float wetness = 0.85;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying vec3 wpos;
// open stair wells of station exits: centre xz, cos, sin / half size xz, on
uniform vec4 hole_a[8];
uniform vec4 hole_b[8];
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	for (int i = 0; i < 8; i++) {
		if (hole_b[i].z > 0.5) {
			vec2 d = wpos.xz - hole_a[i].xy;
			vec2 l = vec2(d.x * hole_a[i].z + d.y * hole_a[i].w, -d.x * hole_a[i].w + d.y * hole_a[i].z);
			if (abs(l.x) < hole_b[i].x && abs(l.y) < hole_b[i].y && wpos.y > -0.6) { discard; }
		}
	}
	float n1 = texture(noise_tex, wpos.xz * 0.05).r;
	float n2 = texture(noise_tex, wpos.xz * 0.31).r;
	float walk = UV2.y;
	float hw = UV2.x;
	float a = abs(UV.x);
	vec3 asphalt = vec3(0.06, 0.062, 0.066) * (0.8 + 0.4 * n2);
	vec3 pave = vec3(0.36, 0.33, 0.29) * (0.85 + 0.3 * n2);
	// paving joints on the sidewalk
	float joint = walk * (step(fract(UV.y / 0.6), 0.06) + step(fract(UV.x / 0.6), 0.06));
	pave *= 1.0 - joint * 0.25;
	vec3 col = mix(asphalt, pave, walk);
	float road = 1.0 - walk;
	float wide = step(5.0, hw);
	float centre = road * step(a, 0.1) * mix(step(fract(UV.y / 9.0), 0.5), 1.0, wide);
	float yellow = centre * wide;
	float edge = road * step(abs(a - hw + 0.35), 0.08) * step(4.0, hw);
	float lanes = road * wide * step(abs(fract(a / 3.3 + 0.5) - 0.5) * 3.3, 0.06) * step(1.0, a) * step(a, hw - 1.0) * step(fract(UV.y / 8.0), 0.45);
	vec3 paint = vec3(0.72, 0.72, 0.68);
	col = mix(col, paint, clamp(edge + lanes + centre * (1.0 - yellow), 0.0, 1.0) * 0.85);
	col = mix(col, vec3(0.75, 0.6, 0.12), yellow * 0.9);
	float puddle = smoothstep(0.6, 0.66, n1 * 0.7 + n2 * 0.3) * road * wetness;
	ALBEDO = col * mix(1.0, 0.55, wetness);
	ROUGHNESS = mix(mix(0.9, 0.5, wetness * road), 0.05, puddle);
	SPECULAR = mix(0.35, 0.3 + 0.2 * wetness, road);
	METALLIC = puddle * 0.2;
}
