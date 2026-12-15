shader_type spatial;
// Wet asphalt, sidewalks and lane markings worked out from world position on one big plane.
uniform float block = 96.0;
uniform float road_w = 16.0;
uniform float walk_w = 4.0;
uniform float wetness = 0.85;
uniform float puddles = 0.6;
uniform float coast_x = -1150.0;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float h(vec2 p){ return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	if (wpos.x < coast_x) { discard; }
	vec2 p = wpos.xz;
	vec2 g = mod(p + block * 0.5, block) - block * 0.5;   // 0 at the road centre lines
	vec2 a = abs(g);
	float on_road_x = step(a.x, road_w * 0.5);
	float on_road_z = step(a.y, road_w * 0.5);
	float road = max(on_road_x, on_road_z);
	float walk = (1.0 - road) * max(step(a.x, road_w * 0.5 + walk_w), step(a.y, road_w * 0.5 + walk_w));
	float n1 = texture(noise_tex, p * 0.05).r;
	float n2 = texture(noise_tex, p * 0.31).r;
	vec3 asphalt = vec3(0.045, 0.047, 0.05) * (0.8 + 0.4 * n2);
	vec3 pave = vec3(0.24, 0.23, 0.22) * (0.85 + 0.3 * n2);
	vec3 lot = vec3(0.09, 0.1, 0.08) * (0.8 + 0.4 * n1);
	vec3 col = mix(lot, pave, walk);
	col = mix(col, asphalt, road);
	// lane markings: dashed centre lines, white edge lines, zebra crossings
	float dash_z = step(fract(p.y / 9.0), 0.5) * step(a.x, 0.12) * on_road_x * (1.0 - on_road_z);
	float dash_x = step(fract(p.x / 9.0), 0.5) * step(a.y, 0.12) * on_road_z * (1.0 - on_road_x);
	float edge = (step(abs(a.x - road_w * 0.5 + 0.4), 0.08) * on_road_x * (1.0 - on_road_z))
			+ (step(abs(a.y - road_w * 0.5 + 0.4), 0.08) * on_road_z * (1.0 - on_road_x));
	float zebra = 0.0;
	float near_cross = step(a.y, road_w * 0.5 + 3.0) * step(road_w * 0.5 - 0.5, a.y) ;
	zebra += on_road_x * near_cross * step(0.5, fract(g.x / 1.2)) * (1.0 - on_road_z);
	float near_cross2 = step(a.x, road_w * 0.5 + 3.0) * step(road_w * 0.5 - 0.5, a.x);
	zebra += on_road_z * near_cross2 * step(0.5, fract(g.y / 1.2)) * (1.0 - on_road_x);
	float paint = clamp(dash_z + dash_x + edge + zebra, 0.0, 1.0);
	col = mix(col, vec3(0.72, 0.72, 0.68), paint * 0.85);
	float yellow = step(abs(a.x - 0.35), 0.08) * on_road_x * (1.0 - on_road_z) * step(0.5, h(floor(p / block)));
	col = mix(col, vec3(0.7, 0.55, 0.1), yellow);
	float puddle = smoothstep(0.55, 0.62, n1 * 0.7 + n2 * 0.3) * puddles * road;
	ALBEDO = col * mix(1.0, 0.55, wetness);
	ROUGHNESS = mix(mix(0.9, 0.32, wetness), 0.02, puddle);
	SPECULAR = 0.5 + 0.3 * wetness;
	METALLIC = puddle * 0.2;
	NORMAL_MAP = vec3(0.5 + (n2 - 0.5) * 0.2 * (1.0 - puddle), 0.5 + (n1 - 0.5) * 0.2 * (1.0 - puddle), 1.0);
}
