shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;

varying vec4 mark;
varying vec3 world_point;

void vertex() {
	mark = INSTANCE_CUSTOM;
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float gravel = fract(sin(dot(floor(world_point.xz * 95.0), vec2(49.21, 17.53))) * 43758.54);
	float rut = 1.0 - smoothstep(0.21, 0.5, abs(UV.x - 0.5));
	float tread = sin((world_point.x + world_point.z) * 103.0 + abs(UV.x - 0.5) * 9.0);
	ALBEDO = mix(vec3(0.20, 0.151, 0.10), vec3(0.112, 0.085, 0.065), mark.g);
	ROUGHNESS = 0.97;
	ALPHA = rut * mark.r * (0.30 + 0.28 * gravel + 0.12 * tread + 0.12 * mark.g);
}
