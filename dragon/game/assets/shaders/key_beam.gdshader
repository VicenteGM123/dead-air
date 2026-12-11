// A soft column of golden light over the dragon's key (additive, always facing the camera around the vertical).
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.75, 0.32);
uniform float strength = 0.6;

void vertex() {
	// Cylindrical billboard: turn around Y to face the camera.
	vec3 cam = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 to_cam = cam - origin;
	to_cam.y = 0.0;
	vec3 z = normalize(to_cam + vec3(0.0001, 0.0, 0.0));
	vec3 x = normalize(cross(vec3(0.0, 1.0, 0.0), z));
	vec3 world = origin + x * VERTEX.x + vec3(0.0, VERTEX.y, 0.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	// UV.y runs from 0 at the top of the quad to 1 at the key: brightest at the key, fading upward and to the sides.
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	float a = pow(across, 2.5) * pow(UV.y, 1.6) * (1.0 - 0.5 * smoothstep(0.93, 1.0, UV.y));
	ALBEDO = color * a * strength;
}
