// A dragon's eye: molten amber with a vertical slit; `open` (0..1) widens the glow, `pupil` the slit.
shader_type spatial;
render_mode unshaded;
uniform float open = 0.0;
uniform float pupil = 0.12;
varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	vec3 p = normalize(lp);
	// eye looks along +Z of the eye node; the slit is vertical (Y)
	float slit = smoothstep(pupil, pupil + 0.05, abs(p.x) / max(0.15, 1.0 - abs(p.y) * 0.8));
	float centre = clamp(p.z, 0.0, 1.0);
	vec3 amber = mix(vec3(1.0, 0.35, 0.02), vec3(1.0, 0.85, 0.3), centre * centre);
	ALBEDO = amber * mix(0.05, 1.0, slit) * (0.4 + 0.6 * centre) * (1.0 + 2.5 * open);
}
