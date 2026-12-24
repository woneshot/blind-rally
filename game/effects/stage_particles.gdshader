shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

varying vec4 particle_data;

void vertex() {
	particle_data = INSTANCE_CUSTOM;
	vec3 origin = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	vec2 extent = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	POSITION = PROJECTION_MATRIX * vec4(origin + vec3(VERTEX.xy * extent, 0.0), 1.0);
}

void fragment() {
	if (particle_data.a <= 0.0) {
		discard;
	}
	vec2 point = UV * 2.0 - 1.0;
	float radius = length(point);
	float kind = floor(particle_data.g * 6.0 + 0.5);
	bool water = kind < 0.5;
	bool dust = kind > 0.5 && kind < 1.5;
	if (water) {
		float glint = 1.0 - smoothstep(0.18, 0.88, length(point - vec2(-0.14, -0.28)));
		ALBEDO = mix(vec3(0.59, 0.72, 0.74), vec3(0.92, 0.97, 0.99), glint);
		ALPHA = (1.0 - smoothstep(0.30, 1.0, radius)) * particle_data.r * 0.73;
	} else if (dust) {
		ALBEDO = vec3(0.62, 0.48, 0.32);
		float curling = sin(point.y * 8.0 + point.x * 4.2) * cos(point.x * 7.1) * 0.12;
		ALPHA = (1.0 - smoothstep(0.12, 1.0, radius + curling)) * particle_data.r * 0.31;
	} else if (kind > 3.5 && kind < 5.5) {
		bool fire = kind > 4.5;
		ALBEDO = fire ? mix(vec3(1.0, 0.22, 0.015), vec3(1.0, 0.8, 0.18), 1.0 - radius) : vec3(0.18, 0.17, 0.15);
		EMISSION = fire ? ALBEDO * 1.3 : vec3(0.0);
		ALPHA = (1.0 - smoothstep(0.15, 1.0, radius)) * particle_data.r * (fire ? 0.8 : 0.38);
	} else {
		bool stone = kind > 2.5 && kind < 3.5;
		ALBEDO = kind > 5.5 ? vec3(0.42, 0.30, 0.09) : stone ? mix(vec3(0.26, 0.226, 0.163), vec3(0.59, 0.54, 0.44), UV.y)
			: mix(vec3(0.29, 0.18, 0.10), vec3(0.65, 0.43, 0.23), UV.y);
		ALPHA = step(abs(point.x + point.y * 0.25) + abs(point.y) * 0.4, 0.78) * particle_data.r;
	}
}
