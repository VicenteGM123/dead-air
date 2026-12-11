// The dragon's hide. UV = (metres along the body, metres around it), UV2 = (belly-plate mask, scale size), both
// baked by dragon/blender/build_dragon.py, so the pattern follows the body and survives skinning. Overlapping
// scales point toward the tail (the scale nearer the head lies on top), each a little different; the belly carries
// broad plates. `glow` lights the cracks between the belly plates and the scale edges from inside (the fire).
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 scale_dark : source_color = vec3(0.36, 0.065, 0.045);
uniform vec3 scale_light : source_color = vec3(0.78, 0.16, 0.07);
uniform vec3 scale_edge : source_color = vec3(1.0, 0.62, 0.26);
uniform vec3 belly_color : source_color = vec3(0.95, 0.7, 0.34);
uniform float scale_len = 0.17;
uniform float glow = 0.0;
uniform float rim_strength = 0.35;
uniform vec3 glow_color : source_color = vec3(1.0, 0.42, 0.08);
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

varying vec2 buv;
varying vec2 extra;

void vertex() {
	buv = UV;
	extra = UV2;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// x: height of the visible scale (0..1), y: closeness to its free edge (0..1), z: shade from the scale above,
// w: random value of that scale.
vec4 scales(vec2 q) {
	float r0 = floor(q.y);
	for (int k = 1; k >= 0; k--) {
		float r = r0 + float(k);
		float off = mod(r, 2.0) * 0.5;
		float c0 = floor(q.x - off);
		for (int j = 0; j <= 1; j++) {
			vec2 centre = vec2(c0 + float(j) + off + 0.0, r + 0.35);
			vec2 d = (q - centre) / vec2(0.6, 0.66);
			float rho = length(d);
			if (rho < 1.0) {
				// shade where the next row's scale overlaps (just below its free edge)
				float r2 = r + 1.0;
				float off2 = mod(r2, 2.0) * 0.5;
				float c2 = floor(q.x - off2 + 0.5);
				float rho2 = min(length((q - vec2(c2 + off2, r2 + 0.35)) / vec2(0.6, 0.66)),
						length((q - vec2(c2 + off2 + (q.x - off2 > c2 ? 1.0 : -1.0), r2 + 0.35)) / vec2(0.6, 0.66)));
				float shade = smoothstep(1.0, 1.25, rho2);
				float keel = 1.0 - abs(d.x);
				float h = (1.0 - rho * rho) * 0.8 + keel * 0.2;
				float edge = smoothstep(0.6, 1.0, rho) * step(d.y, 0.2);
				return vec4(h, edge, shade, hash(vec2(c0 + float(j), r)));
			}
		}
	}
	return vec4(0.0, 1.0, 0.0, 0.5);
}

vec3 bump(vec3 n, vec3 p, float h, float k) {
	vec3 dpdx = dFdx(p);
	vec3 dpdy = dFdy(p);
	vec3 r1 = cross(dpdy, n);
	vec3 r2 = cross(n, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	return normalize(abs(det) * n - k * grad);
}

void fragment() {
	float size = max(extra.y, 0.08);
	float L = scale_len * size;
	vec2 q = vec2(buv.y / (L * 0.95), buv.x / L);
	float px = length(fwidth(q));
	float detail = 1.0 - smoothstep(0.35, 0.9, px);
	vec4 big = texture(noise_tex, buv * vec2(0.05, 0.11));
	vec4 sc = scales(q);
	vec3 scale_col = mix(scale_dark, scale_light, 0.35 + 0.65 * sc.w * sc.z);
	scale_col *= mix(0.75, 1.15, big.r);
	scale_col = mix(scale_col, scale_edge * 0.75, sc.y * 0.45 * sc.z);
	scale_col *= mix(0.45, 1.0, sc.z);
	float h_scale = sc.x * sc.z;
	// belly plates: broad transverse bands
	float pl = buv.x / (L * 2.2);
	float t = fract(pl);
	float plate_h = smoothstep(0.0, 0.18, t) * (1.0 - smoothstep(0.82, 1.0, t));
	float crack = 1.0 - smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.88, 1.0, t));
	vec3 plate_col = belly_color * (0.82 + 0.3 * hash(vec2(floor(pl), 3.0))) * mix(0.55, 1.0, plate_h);
	float belly = smoothstep(0.35, 0.6, extra.x);
	vec3 avg_scale = mix(scale_dark, scale_light, 0.55) * 0.85 * mix(0.75, 1.15, big.r);
	vec3 avg_plate = belly_color * 0.85;
	vec3 col = mix(mix(avg_scale, scale_col, detail), mix(avg_plate, plate_col, detail), belly);
	col *= COLOR.rgb;
	float h = mix(h_scale, plate_h, belly) * detail;
	NORMAL = bump(NORMAL, VERTEX, h * L * 0.35, 1.0);
	ALBEDO = col;
	METALLIC = mix(0.25 * sc.y * detail, 0.1, belly);
	ROUGHNESS = mix(mix(0.5, 0.32, sc.y * detail), 0.55, belly);
	SPECULAR = 0.55;
	RIM = 0.35;
	RIM_TINT = 0.7;
	// The fire inside: glowing seams between the belly plates (and faintly between scales).
	float seam = mix((1.0 - sc.z) * 0.3, crack, belly);
	EMISSION = glow_color * glow * (seam * 3.0 + belly * 0.25);
	// A soft warm rim (storybook lighting): the silhouette reads against the gold even in shadow.
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	EMISSION += mix(scale_light, belly_color, 0.4) * rim * rim_strength;
}
