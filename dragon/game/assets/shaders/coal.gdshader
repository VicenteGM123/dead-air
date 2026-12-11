// Glowing coals (braziers): dark crust with hot cracks that breathe.
shader_type spatial;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 hot : source_color = vec3(1.0, 0.42, 0.1);
varying vec3 opos;

void vertex() {
	opos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 n = texture(noise_tex, opos.xz * 1.7 + opos.y * 0.6);
	vec4 m = texture(noise_tex, opos.xz * 0.5 + vec2(TIME * 0.02, TIME * 0.013));
	float crack = smoothstep(0.55, 0.85, n.b + n.g * 0.4);
	float pulse = 0.7 + 0.3 * sin(TIME * 2.3 + m.r * 9.0);
	ALBEDO = vec3(0.05, 0.04, 0.035);
	ROUGHNESS = 0.9;
	EMISSION = hot * (crack * 3.5 + 0.35 * m.g) * pulse;
}
