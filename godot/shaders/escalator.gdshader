shader_type spatial;
// Escalator treads: grooved aluminium steps sliding past, with yellow edge lines.
uniform float speed = 0.5;
void fragment() {
	float u = (UV.x + UV.y) * 2.5 + TIME * speed * 2.5;
	float step_edge = smoothstep(0.92, 0.97, fract(u));
	float groove = 0.5 + 0.5 * sin(UV.x * 380.0 + UV.y * 380.0);
	vec3 alu = vec3(0.42, 0.43, 0.45) * (0.75 + 0.25 * groove);
	ALBEDO = mix(alu, vec3(0.9, 0.72, 0.05), step_edge);
	METALLIC = 0.7;
	ROUGHNESS = 0.4;
}
