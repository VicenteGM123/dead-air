// A soft beam of light (additive): bright along its axis, fading at the rim and toward its ends. Volumetric fog
// does the real scattering; this keeps the shaft readable on every quality setting.
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 color : source_color = vec3(0.65, 0.78, 1.0);
uniform float strength = 0.12;
uniform float top_fade = 0.15;
uniform float bottom_fade = 0.35;
varying float h;

void vertex() {
	h = UV.y; // 0 top .. 1 bottom on Godot's CylinderMesh
}

void fragment() {
	float rim = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 2.2);
	float ends = smoothstep(0.0, top_fade, h) * (1.0 - smoothstep(1.0 - bottom_fade, 1.0, h));
	float flicker = 0.92 + 0.08 * sin(TIME * 0.7 + h * 6.0);
	ALBEDO = color * strength * rim * ends * flicker;
}
