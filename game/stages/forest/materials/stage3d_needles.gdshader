shader_type spatial;
render_mode cull_disabled;

uniform sampler2D grain_texture : filter_linear_mipmap, repeat_enable;
varying vec3 local_point;

void vertex() {
	local_point = VERTEX;
}

void fragment() {
	vec2 grain_uv = vec2(local_point.x + local_point.z * 0.58, local_point.y * 0.3 + local_point.z * 0.76);
	float needles = texture(grain_texture, grain_uv * vec2(0.19, 0.58)).r;
	float bunches = texture(grain_texture, grain_uv * 0.10).r;
	ALBEDO = COLOR.rgb * (0.57 + 0.19 * bunches + 0.31 * needles);
	ROUGHNESS = 0.99;
	SPECULAR = 0.13;
}
