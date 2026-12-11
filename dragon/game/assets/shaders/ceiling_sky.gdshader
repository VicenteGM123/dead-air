// The vault's painted sky: deep blue coffers scattered with gilded stars that catch the light (and gently twinkle).
// Stars come from a jittered grid in world X/Z (the coffers face down), so tiles line up across the whole ceiling.
shader_type spatial;

uniform vec3 sky_top : source_color = vec3(0.05, 0.11, 0.33);
uniform vec3 sky_low : source_color = vec3(0.1, 0.2, 0.48);
uniform vec3 star_color : source_color = vec3(1.0, 0.8, 0.42);
uniform float star_cell = 0.55;
uniform float star_glow = 1.6;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

void fragment() {
	vec2 p = wpos.xz / star_cell;
	vec2 c = floor(p);
	vec2 f = fract(p);
	float star = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 h = hash2(c + g);
			if (h.x > 0.42) {
				continue; // most cells are empty sky
			}
			vec2 d = g + 0.15 + 0.7 * hash2(c + g + 17.0) - f;
			float size = mix(0.05, 0.14, h.y);
			// a four-pointed star: a bright core and two thin crossed rays
			float core = smoothstep(size, 0.0, length(d));
			float rays = smoothstep(size * 2.6, 0.0, abs(d.x) + abs(d.y) * 7.0) + smoothstep(size * 2.6, 0.0, abs(d.y) + abs(d.x) * 7.0);
			float tw = 0.75 + 0.25 * sin(TIME * (0.8 + h.y * 1.7) + h.x * 40.0);
			star = max(star, (core + rays * 0.6) * tw);
		}
	}
	float n = texture(noise_tex, wpos.xz * 0.03).r;
	vec3 sky = mix(sky_top, sky_low, n);
	ALBEDO = mix(sky, star_color, clamp(star, 0.0, 1.0));
	METALLIC = clamp(star, 0.0, 1.0) * 0.8;
	ROUGHNESS = mix(0.85, 0.3, clamp(star, 0.0, 1.0));
	EMISSION = star_color * star * star_glow + sky * 0.12;
}
