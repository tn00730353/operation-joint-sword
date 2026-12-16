shader_type spatial;
// Station finishes: granite floor tiles, enamel wall panels, ceiling slats.
// UV is in metres on each face, so the tiles keep their real size on every surface.
uniform vec3 base : source_color = vec3(0.62, 0.62, 0.6);
uniform vec3 grout : source_color = vec3(0.4, 0.4, 0.4);
uniform vec2 tile = vec2(0.6, 0.6);
uniform float line_w = 0.006;
uniform float rough = 0.35;
uniform float metal = 0.0;
uniform float speckle = 0.08;
uniform float vary = 0.05;
uniform float emit = 0.0;
uniform vec3 emit_col : source_color = vec3(1.0);

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	vec2 g = UV / tile;
	vec2 id = floor(g);
	vec2 f = fract(g);
	vec2 e = min(f, 1.0 - f) * tile;
	// grout lines widen into a soft fade where they get finer than a pixel, so no moire
	vec2 fw = fwidth(UV);
	float px = max(fw.x, fw.y);
	float lw = max(line_w, px * 0.75);
	float l = (1.0 - smoothstep(lw * 0.5, lw * 0.5 + px, min(e.x, e.y))) * clamp(line_w / lw, 0.0, 1.0);
	l *= 1.0 - smoothstep(0.25, 0.6, px / min(tile.x, tile.y));
	float n = h21(floor(UV * 90.0));
	float v = (h21(id) - 0.5) * vary;
	vec3 c = base * (1.0 + v) * (1.0 - speckle * 0.5 + speckle * n);
	ALBEDO = mix(c, grout, l);
	ROUGHNESS = mix(rough, 0.9, l);
	METALLIC = metal;
	EMISSION = emit_col * emit;
}
