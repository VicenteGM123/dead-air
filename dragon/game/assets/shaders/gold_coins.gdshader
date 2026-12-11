// The dragon's hoard: a surface made of overlapping coins, generated per pixel in world space (XZ). Each cell of a
// jittered grid holds one tilted coin; where coins overlap the highest one wins, gaps show deep, shadowed gold.
// Coins catch the lights with their own tilt (glints move as you walk). Far away the pattern fades to a smooth,
// softly glittering gold so it never shimmers.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 gold : source_color = vec3(1.0, 0.79, 0.33);
uniform vec3 deep : source_color = vec3(0.58, 0.36, 0.1);
uniform float coin_radius = 0.035;
uniform float cell = 0.052;
uniform float tilt_max = 0.45;
uniform float roughness_coin = 0.24;
uniform float warmth = 0.2; // the hoard glows a little on its own: warm gold even where no lamp reaches
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

vec3 hash3(vec2 p) {
	vec3 q = vec3(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)), dot(p, vec2(419.2, 371.9)));
	return fract(sin(q) * 43758.5453);
}

// Top coin at `uv` (metres): x = normalised distance to its centre (>1: gap), yz = tilt, w = random id.
vec4 coins(vec2 uv, float seed) {
	vec2 g = floor(uv / cell);
	vec2 f = uv / cell - g;
	float best_h = -1e9;
	vec4 res = vec4(2.0, 0.0, 0.0, 0.0);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 o = vec2(float(i), float(j));
			vec2 id = g + o + seed;
			vec3 r = hash3(id);
			vec2 c = (o + 0.1 + 0.8 * r.xy - f) * cell;
			vec2 tilt = (hash2(id + 17.3) - 0.5) * 2.0 * tilt_max;
			float rad = coin_radius * (0.85 + 0.3 * r.z);
			// Foreshortened disc: a tilted coin covers an ellipse.
			float d = length(c * (1.0 + abs(tilt) * 0.25)) / rad;
			float h = r.z * 0.02 - dot(tilt, -c);
			if (d < 1.0 && h > best_h) {
				best_h = h;
				res = vec4(d, tilt, r.z);
			}
		}
	}
	return res;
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
	vec2 uv = wpos.xz;
	float px = length(fwidth(uv));
	float detail = 1.0 - smoothstep(coin_radius * 0.12, coin_radius * 0.9, px);
	vec4 big = texture(noise_tex, uv * 0.06);
	vec4 mid = texture(noise_tex, uv * 0.6);
	// What the coins average to from afar (so the fade to the smooth far look has no seam).
	vec3 far_col = mix(gold, deep, 0.3) * (0.9 + 0.2 * big.r);
	vec3 col = far_col;
	float rough = 0.42;
	float occl = 0.85;
	vec3 n_far = normalize(wnrm + vec3(mid.r - 0.5, 0.0, mid.g - 0.5) * 0.3);
	if (detail > 0.001) {
		vec4 c = coins(uv, 0.0);
		float depth = 0.0;
		if (c.x >= 1.0) {
			// Through the gaps: a second, deeper layer of coins (in shade), and only then the dark bottom.
			c = coins(uv + vec2(0.0173, 0.0291), 31.0);
			depth = 1.0;
		}
		float gap = step(1.0, c.x);
		float d = min(c.x, 1.0);
		float rim = smoothstep(0.78, 0.9, d) * (1.0 - smoothstep(0.93, 1.0, d));
		float relief = smoothstep(0.42, 0.36, d) * 0.5 + smoothstep(0.62, 0.55, d) * smoothstep(0.5, 0.56, d) * 0.6;
		vec3 coin_n = normalize(wnrm + vec3(c.y, 0.0, c.z) * (1.0 - gap));
		vec3 n_world = normalize(mix(n_far, coin_n, detail));
		vec3 coin_col = gold * (0.88 + 0.24 * c.w) * (1.0 - depth * 0.45);
		vec3 gap_col = deep * (0.5 + 0.4 * mid.g);
		col = mix(far_col, mix(coin_col, gap_col, gap), detail);
		float o = (1.0 - gap * 0.6) * (1.0 - depth * 0.3) * (1.0 - smoothstep(0.86, 1.0, d) * 0.3);
		occl = mix(occl, o, detail);
		rough = mix(rough, mix(roughness_coin + depth * 0.1, 0.6, gap), detail);
		float h = (rim * 0.6 + relief * 0.25) * (1.0 - gap) * 0.0025;
		vec3 n_view = (VIEW_MATRIX * vec4(n_world, 0.0)).xyz;
		NORMAL = bump(n_view, VERTEX, h * detail, 1.0);
	} else {
		NORMAL = (VIEW_MATRIX * vec4(n_far, 0.0)).xyz;
	}
	col *= 0.85 + 0.3 * big.g;
	ALBEDO = col * occl;
	METALLIC = 1.0;
	ROUGHNESS = rough;
	SPECULAR = 0.5;
	AO = occl;
	EMISSION = gold * warmth * occl * (0.6 + 0.8 * big.r);
}
