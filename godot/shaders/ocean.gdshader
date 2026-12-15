shader_type spatial;
render_mode cull_disabled;
// Gerstner waves for a night sea in rain.
uniform vec4 wave_a = vec4(1.0, 0.3, 0.18, 46.0);
uniform vec4 wave_b = vec4(0.4, 1.0, 0.14, 23.0);
uniform vec4 wave_c = vec4(-0.7, 0.6, 0.10, 11.0);
uniform vec4 wave_d = vec4(0.2, -0.9, 0.06, 5.5);
uniform float height_scale = 1.0;
uniform vec3 deep : source_color = vec3(0.004, 0.018, 0.028);
uniform vec3 shallow : source_color = vec3(0.02, 0.07, 0.08);
uniform vec3 foam_col : source_color = vec3(0.6, 0.65, 0.68);
varying float crest;
varying vec3 wpos;
vec3 gerstner(vec4 w, vec3 p, inout vec3 tan, inout vec3 bin) {
	float k = 6.28318 / w.w;
	float c = sqrt(9.8 / k);
	vec2 d = normalize(w.xy);
	float f = k * (dot(d, p.xz) - c * TIME);
	float a = w.z / k * height_scale;
	tan += vec3(-d.x * d.x * (w.z * sin(f)), d.x * (w.z * cos(f)), -d.x * d.y * (w.z * sin(f)));
	bin += vec3(-d.x * d.y * (w.z * sin(f)), d.y * (w.z * cos(f)), -d.y * d.y * (w.z * sin(f)));
	return vec3(d.x * (a * cos(f)), a * sin(f), d.y * (a * cos(f)));
}
void vertex() {
	vec3 gp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 tan = vec3(1.0, 0.0, 0.0);
	vec3 bin = vec3(0.0, 0.0, 1.0);
	vec3 off = gerstner(wave_a, gp, tan, bin) + gerstner(wave_b, gp, tan, bin) + gerstner(wave_c, gp, tan, bin) + gerstner(wave_d, gp, tan, bin);
	VERTEX += off;
	NORMAL = normalize(cross(bin, tan));
	crest = off.y;
	wpos = gp;
}
float h(vec2 p){ return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	vec3 col = mix(deep, shallow, clamp(crest * 0.4 + 0.3, 0.0, 1.0));
	// rain rings: tiny bright specks that flicker
	vec2 cell = floor(wpos.xz * 1.5);
	float ring = step(0.985, h(cell + floor(TIME * 6.0)));
	float foam = smoothstep(0.9, 1.6, crest) * (0.6 + 0.4 * h(floor(wpos.xz * 4.0)));
	ALBEDO = mix(col, foam_col, foam);
	ROUGHNESS = mix(0.08, 0.6, foam) + ring * 0.3;
	METALLIC = 0.0;
	SPECULAR = 0.6 + fres * 0.4;
}
