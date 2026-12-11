// Folded wing membrane: thin leather with veins; light behind it shines through red.
shader_type spatial;
render_mode diffuse_burley;
uniform vec3 color : source_color = vec3(0.3, 0.07, 0.05);
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

void fragment() {
	vec4 n = texture(noise_tex, UV * vec2(0.6, 0.9));
	float veins = smoothstep(0.75, 0.95, n.b + 0.25 * n.g);
	ALBEDO = color * (0.7 + 0.5 * n.r) * (1.0 - veins * 0.45);
	ROUGHNESS = 0.62;
	BACKLIGHT = vec3(0.55, 0.12, 0.05) * (1.0 - veins);
	RIM = 0.2;
}
