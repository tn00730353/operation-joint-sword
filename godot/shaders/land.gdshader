shader_type spatial;
render_mode cull_disabled;
// Open ground between the streets: wet soil, grass verges and car parks.
uniform float wetness = 0.85;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float n1 = texture(noise_tex, wpos.xz * 0.02).r;
	float n2 = texture(noise_tex, wpos.xz * 0.21).r;
	vec3 grass = vec3(0.07, 0.11, 0.06) * (0.8 + 0.4 * n2);
	vec3 lot = vec3(0.11, 0.11, 0.1) * (0.8 + 0.4 * n2);
	vec3 col = mix(lot, grass, smoothstep(0.4, 0.6, n1));
	ALBEDO = col * mix(1.0, 0.6, wetness);
	ROUGHNESS = mix(0.95, 0.5, wetness);
}
