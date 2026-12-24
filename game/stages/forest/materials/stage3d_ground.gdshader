shader_type spatial;

uniform sampler2D grain_texture : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float grit = texture(grain_texture, world_xz * 0.48).r;
	float clusters = texture(grain_texture, world_xz * 0.062).r;
	float patches = texture(grain_texture, world_xz * vec2(0.029, 0.041)).r;
	float worn = smoothstep(0.72, 0.91, clusters);
	vec3 soil = COLOR.rgb * mix(vec3(0.76, 0.77, 0.71), vec3(0.92, 0.90, 0.83), worn);
	float moisture = COLOR.a * smoothstep(0.14, 0.85, COLOR.a * 0.61 + clusters * 0.37);
	float slick = moisture * smoothstep(0.78, 0.96, clusters + patches * 0.12);
	ALBEDO = soil * (0.67 + grit * 0.32 + patches * 0.07) * mix(vec3(1.0), vec3(0.51, 0.62, 0.59), moisture);
	ROUGHNESS = mix(0.97, 0.25, slick);
	SPECULAR = mix(0.18, 0.47, slick);
}
