// Horns, spikes, claws, teeth: dark at the root, bone-ivory toward the tip, with growth rings.
shader_type spatial;
uniform vec3 root_color : source_color = vec3(0.12, 0.07, 0.05);
uniform vec3 tip_color : source_color = vec3(0.88, 0.8, 0.64);

void fragment() {
	float t = clamp(UV.x, 0.0, 1.0);
	float rings = 0.88 + 0.12 * sin(t * 70.0);
	ALBEDO = mix(root_color, tip_color, smoothstep(0.15, 0.95, t)) * rings;
	ROUGHNESS = mix(0.6, 0.28, t);
	SPECULAR = 0.5;
}
