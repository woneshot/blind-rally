shader_type sky;

uniform float overcast : hint_range(0.0, 1.0) = 0.0;

float hash_cell(vec2 cell) {
	vec3 value = fract(vec3(cell.xyx) * 0.1031);
	value += dot(value, value.yzx + 33.33);
	return fract((value.x + value.y) * value.z);
}

float cloud_noise(vec2 at) {
	vec2 id = floor(at);
	vec2 t = fract(at);
	t = t * t * (3.0 - 2.0 * t);
	return mix(mix(hash_cell(id), hash_cell(id + vec2(1, 0)), t.x),
		mix(hash_cell(id + vec2(0, 1)), hash_cell(id + vec2(1, 1)), t.x), t.y);
}

void sky() {
	float height = max(EYEDIR.y, 0.0);
	vec3 horizon = vec3(0.72, 0.79, 0.82);
	vec3 zenith = vec3(0.19, 0.36, 0.56);
	vec3 shade = mix(horizon, zenith, pow(height, 0.45));
	if (EYEDIR.y > 0.0) {
		vec2 plane = EYEDIR.xz * (0.89 / (height + 0.19)) + vec2(11.2, -28.1);
		vec2 stretched = plane * vec2(1.35, 2.4);
		float clouds = 0.53 * cloud_noise(stretched) + 0.26 * cloud_noise(stretched * 2.09)
			+ 0.13 * cloud_noise(stretched * 4.23) + 0.08 * cloud_noise(stretched * 8.57);
		float cover = smoothstep(0.48, 0.72, clouds) * smoothstep(0.0, 0.21, height);
		float glow = 0.0;
		if (LIGHT0_ENABLED) {
			float sun_angle = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
			glow = pow(sun_angle, 32.0);
			shade += vec3(0.43, 0.27, 0.12) * glow + vec3(1.0, 0.82, 0.62) * smoothstep(0.99955, 0.99986, sun_angle);
		}
		shade = mix(shade, mix(vec3(0.57, 0.65, 0.73), vec3(0.94, 0.90, 0.82), clouds + glow * 0.2), cover);
		shade = mix(shade, mix(vec3(0.36, 0.42, 0.46), vec3(0.68, 0.73, 0.73), clouds), overcast);
	}
	COLOR = mix(vec3(0.39, 0.45, 0.43), shade, smoothstep(-0.26, 0.0, EYEDIR.y));
}
