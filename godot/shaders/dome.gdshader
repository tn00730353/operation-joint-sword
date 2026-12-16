shader_type spatial;
render_mode cull_disabled, unshaded;
// Stained glass lit from behind, in the spirit of a great glass dome: thousands of small panes
// in four colour themes around the circle (water, earth, light, fire), held in dark lead lines.
// Panels are laid out in polar coordinates around the dome centre (in the mesh's own space), so the
// same material works on the dome and the pillars beneath it.
uniform vec3 centre = vec3(0.0);
uniform float rings = 46.0;       // panes from the middle to the rim
uniform float spokes = 140.0;     // panes round the rim
uniform float glow = 1.8;
uniform float pillar = 0.0;       // 1 on a pillar: panes laid out by height and angle instead

varying vec3 lp;

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

vec3 theme(float a, float n) {
	// a in 0..1 round the circle
	vec3 water = mix(vec3(0.05, 0.25, 0.75), vec3(0.1, 0.65, 0.7), n);
	vec3 earth = mix(vec3(0.15, 0.45, 0.12), vec3(0.65, 0.42, 0.12), n);
	vec3 light = mix(vec3(0.95, 0.78, 0.2), vec3(1.0, 0.96, 0.75), n);
	vec3 fire = mix(vec3(0.85, 0.08, 0.05), vec3(1.0, 0.45, 0.05), n);
	float q = a * 4.0;
	vec3 c = water;
	c = mix(c, earth, smoothstep(0.85, 1.15, q));
	c = mix(c, light, smoothstep(1.85, 2.15, q));
	c = mix(c, fire, smoothstep(2.85, 3.15, q));
	c = mix(c, water, smoothstep(3.85, 4.0, q));
	return c;
}

void vertex() {
	lp = VERTEX - centre;
}

void fragment() {
	float ang = atan(lp.z, lp.x) / 6.2831853 + 0.5;
	float r = length(lp.xz);
	vec2 g;
	if (pillar > 0.5) {
		g = vec2(ang * 48.0, lp.y * 2.2);
	} else {
		float rn = clamp(r / 15.0, 0.0, 1.0);
		// each ring has as many panes as fit round it, so panes stay roughly square
		float ring = floor(rn * rings);
		float n = max(6.0, floor(spokes * (ring + 0.5) / rings));
		g = vec2(ang * n, rn * rings);
	}
	vec2 id = floor(g);
	vec2 f = fract(g);
	// jitter the pane edges a little so the lead lines are not ruled straight
	float j = h21(id) * 0.18;
	vec2 e = min(f, 1.0 - f) - j * 0.2;
	vec2 fw = fwidth(g);
	float lead = 1.0 - smoothstep(0.03, 0.03 + max(fw.x, fw.y) * 1.2, min(e.x, e.y));
	float n = h21(id + 3.7);
	// swirls: a slow spiral band mixes neighbouring themes, the middle burns gold
	float sw = sin(ang * 6.2831853 * 3.0 + r * 0.45) * 0.08;
	vec3 c = theme(fract(ang + sw), n);
	float mid = 1.0 - smoothstep(0.0, 5.5, r);
	if (pillar < 0.5) {
		c = mix(c, vec3(1.0, 0.82, 0.4), mid * 0.85);
	}
	c *= 0.75 + 0.5 * h21(id + 9.1);
	c = mix(c, vec3(0.03, 0.025, 0.02), lead);
	ALBEDO = c * glow;
}
