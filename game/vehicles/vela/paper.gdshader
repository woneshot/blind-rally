shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D print_texture : source_color, filter_linear;
uniform float lift = 0.0;
void vertex() {
	float corner = smoothstep(0.45, 1.0, UV.x) * smoothstep(0.35, 1.0, UV.y);
	VERTEX.z += lift * corner;
	VERTEX.y += lift * 0.32 * corner;
}
void fragment() {
	ALBEDO = texture(print_texture, UV).rgb;
}
