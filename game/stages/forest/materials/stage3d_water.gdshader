shader_type spatial;
render_mode cull_disabled, diffuse_burley;

void fragment() {
	vec2 stream = UV;
	float depth = COLOR.r;
	float shore = COLOR.g;
	float current = TIME * 1.18;
	float primary = stream.x * 5.3 + stream.y * 2.0 - current * 4.0;
	float crossing = -stream.x * 3.3 + stream.y * 8.8 + current * 2.1;
	float broad = sin(stream.x * 1.9 - current * 1.82 + sin(stream.y * 1.01) * 2.1);
	float break_up = sin(stream.y * 1.8 + stream.x * 0.77 - current) * 0.34 + 0.66;
	float wave = sin(primary + broad * 0.83);
	float ruffle = sin(crossing);
	vec3 slope = TANGENT * (cos(primary + broad * 0.83) * 0.066) + BINORMAL * (cos(crossing) * 0.043);
	NORMAL = normalize(NORMAL + slope);

	float angle = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float reflection = 0.025 + 0.62 * pow(1.0 - angle, 3.3);
	float bed_pattern = sin(stream.x * 3.41 + stream.y * 9.7) * sin(stream.x * 7.2 - stream.y * 4.1);
	float caustic = smoothstep(0.58, 0.93, wave * 0.72 + ruffle * 0.28) * (1.0 - smoothstep(0.08, 0.50, depth));
	vec3 gravel = vec3(0.25, 0.225, 0.149) * (0.89 + bed_pattern * 0.17);
	vec3 shallow = gravel + vec3(0.015, 0.108, 0.101) + vec3(0.08, 0.15, 0.125) * caustic;
	vec3 deep = vec3(0.028, 0.092, 0.102);
	vec3 water = mix(shallow, deep, smoothstep(0.04, 0.83, depth));

	// Directional skytint is composited over the lit water. Environment specular adds the sun.
	vec3 sky = mix(vec3(0.29, 0.37, 0.42), vec3(0.48, 0.60, 0.65), break_up);
	float bank = smoothstep(0.52, 0.96, shore) * (0.47 + broad * 0.21);
	float froth = bank * smoothstep(0.70, 0.96, wave * 0.65 + ruffle * 0.35);
	float silver = smoothstep(0.84, 0.99, wave * 0.82 + ruffle * 0.18) * break_up * 0.13;
	ALBEDO = mix(mix(water, sky, reflection), vec3(0.76, 0.81, 0.73), froth + silver);
	ROUGHNESS = mix(0.26, 0.55, froth);
	SPECULAR = 0.65;
}
