shader_type spatial;
render_mode cull_disabled;
// The white canopy over the Kaohsiung station plaza: a soft cloud with round skylights cut out.
uniform vec4 holes[8];
uniform int hole_n = 0;
uniform float lit = 0.35;
uniform vec2 half_size = vec2(100.0, 60.0);
varying vec2 lp;

void vertex() {
	lp = VERTEX.xz;
}

float h21(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	// outline: a rounded oblong with a slow wobble, so the edge reads as a cloud and not a box
	vec2 q = lp / half_size;
	float ang = atan(q.y, q.x);
	float wob = 1.0 + 0.05 * sin(ang * 5.0 + 1.3) + 0.03 * sin(ang * 9.0);
	float r = pow(pow(abs(q.x), 4.0) + pow(abs(q.y), 4.0), 0.25);
	if (r > wob) discard;
	float ring = 1.0;
	for (int i = 0; i < hole_n; i++) {
		float d = length(lp - holes[i].xy) - holes[i].z;
		if (d < 0.0) discard;
		ring = min(ring, smoothstep(0.0, 1.6, d));
	}
	// the underside is made of long white slats with thin dark gaps
	// faded out where a slat gets thinner than a pixel, so the far skin stays clean instead of shimmering
	float sx = lp.x / 1.2;
	float fw = fwidth(sx);
	float slat = smoothstep(0.0, 0.05 + fw, abs(fract(sx) - 0.5) - 0.45);
	slat = mix(slat, 0.9, smoothstep(0.08, 0.3, fw));
	vec3 base = vec3(0.93, 0.94, 0.93) * (0.97 + 0.03 * h21(floor(lp / vec2(1.2, 6.0))));
	base *= mix(0.78, 1.0, slat);
	// the rim of each skylight is bright metal
	ALBEDO = mix(vec3(0.98), base, ring);
	ROUGHNESS = mix(0.25, 0.55, ring);
	METALLIC = mix(0.7, 0.0, ring);
	float edge = smoothstep(wob - 0.012, wob, r);
	ALBEDO = mix(ALBEDO, vec3(0.82, 0.83, 0.84), edge);
	// washed from below by the plaza's uplights, so the skin glows softly after dark
	EMISSION = ALBEDO * lit * (FRONT_FACING ? 1.0 : 0.25);
}
