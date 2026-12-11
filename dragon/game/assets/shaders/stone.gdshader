// Dwarven stone: world-space triplanar grain, per-block tint (vertex colour), cracks, optional gold veins, and a
// bump from the same noise (surface-gradient bump mapping, no tangents or UVs needed). Used by every stone surface
// of the halls (MatLib: stone, stone_trim, stone_dark).
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 base_color : source_color = vec3(0.33, 0.37, 0.35);
uniform vec3 alt_color : source_color = vec3(0.42, 0.41, 0.37);
uniform float roughness_base = 0.82;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float big_scale = 0.07;
uniform float fine_scale = 0.55;
uniform float crack_amount = 0.55;
uniform float bump_strength = 0.02;
uniform float vein_amount = 0.0;
uniform vec3 vein_color : source_color = vec3(1.0, 0.72, 0.32);
uniform float use_vertex_color = 1.0;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec4 tri(vec3 p, vec3 w, float s) {
	return texture(noise_tex, p.zy * s) * w.x + texture(noise_tex, p.xz * s + vec2(0.37, 0.11)) * w.y
		+ texture(noise_tex, p.xy * s + vec2(0.71, 0.53)) * w.z;
}

// Tangent-space slopes of the relief (xy) from the baked normal texture: fine relief in RG, grain in BA.
vec2 slope(vec2 uv, float k_fine, float k_grain) {
	vec4 t = texture(nrm_tex, uv) * 2.0 - 1.0;
	return t.xy * k_fine + t.zw * k_grain;
}

// Triplanar "whiteout" normal blend in world space (same projections as tri()).
vec3 tri_normal(vec3 p, vec3 n, vec3 w, float s, float k_fine, float k_grain) {
	vec2 sx = slope(p.zy * s, k_fine, k_grain);
	vec2 sy = slope(p.xz * s + vec2(0.37, 0.11), k_fine, k_grain);
	vec2 sz = slope(p.xy * s + vec2(0.71, 0.53), k_fine, k_grain);
	vec3 nx = vec3(n.x, sx.y + n.y, sx.x + n.z);
	vec3 ny = vec3(sy.x + n.x, n.y, sy.y + n.z);
	vec3 nz = vec3(sz.x + n.x, sz.y + n.y, n.z);
	return normalize(nx * w.x + ny * w.y + nz * w.z);
}

void fragment() {
	vec3 w = pow(abs(wnrm), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec4 big = tri(wpos, w, big_scale);
	vec4 fine = tri(wpos, w, fine_scale);
	vec4 micro = tri(wpos, w, fine_scale * 4.1);
	vec3 col = mix(base_color, alt_color, smoothstep(0.25, 0.75, big.r));
	// Broad mottling, little speckle: dressed stone, not sand.
	col *= 0.86 + 0.18 * big.g + 0.1 * (fine.g - 0.5);
	col *= 0.97 + 0.06 * micro.a;
	col *= mix(vec3(1.0), COLOR.rgb, use_vertex_color);
	float crack = fine.b * crack_amount;
	col *= 1.0 - crack * 0.75;
	// Gold veins: thin ridges of the large noise.
	float ridge = 1.0 - abs(big.r * 2.0 - 1.0);
	float vein = smoothstep(0.975, 0.993, ridge) * vein_amount * smoothstep(0.35, 0.7, fine.r);
	float k = bump_strength * 25.0 * (1.0 - vein);
	vec3 wn = tri_normal(wpos, normalize(wnrm), w, fine_scale, k, k * 0.15);
	wn = normalize(wn + (tri_normal(wpos, normalize(wnrm), w, fine_scale * 4.1, 0.0, k * 0.12) - normalize(wnrm)));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	ALBEDO = mix(col, vein_color, vein);
	METALLIC = vein;
	ROUGHNESS = mix(clamp(roughness_base + (fine.r - 0.5) * 0.2, 0.0, 1.0), 0.3, vein);
	SPECULAR = 0.35;
	EMISSION = vein_color * vein * 0.06;
}
