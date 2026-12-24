shader_type spatial;

varying vec3 trunk;

float grain(vec2 p) {
	vec2 id = floor(p);
	vec2 f = smoothstep(vec2(0), vec2(1), fract(p));
	vec4 h = fract(sin(vec4(dot(id, vec2(11.3, 41.7)),
		dot(id + vec2(1, 0), vec2(11.3, 41.7)),
		dot(id + vec2(0, 1), vec2(11.3, 41.7)),
		dot(id + vec2(1, 1), vec2(11.3, 41.7)))) * 43758.545);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

void vertex() {
	trunk = VERTEX;
}

void fragment() {
	float around = atan(trunk.z, trunk.x) * 9.55;
	vec2 bark_space = vec2(around, trunk.y);
	float wave = grain(bark_space * vec2(0.49, 0.81)) * 1.2;
	float scarring = grain(bark_space * vec2(0.42, 5.1));
	float furrow = sin(around * 3.69 + wave * 4.2 + trunk.y * 0.43) * 0.5 + 0.5;
	float plate = smoothstep(0.05, 0.55, furrow + scarring * 0.38);
	float weathered = grain(vec2(around * 3.1, trunk.y * 19.0));
	vec3 dark_fissure = vec3(0.39, 0.33, 0.28);
	vec3 weathered_ridge = vec3(1.05, 0.88, 0.76);
	ALBEDO = COLOR.rgb * mix(dark_fissure, weathered_ridge, plate)
		* (0.63 + scarring * 0.37 + weathered * 0.24);
	ROUGHNESS = 0.97;
	SPECULAR = 0.16;
}
