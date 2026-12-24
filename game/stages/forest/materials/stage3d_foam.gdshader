shader_type spatial;
render_mode cull_disabled, specular_disabled;

void fragment() {
	vec2 p = UV;
	float swirl = sin(9.0 * p.x + 8.8 * p.y - TIME * 4.9);
	float pocket = atan(p.y, p.x + 0.08);
	float eddy = sin(pocket * 8.0 - TIME * 2.2 + p.x * 14.0);
	float trail = abs(p.y - sin(p.x * 5.3 - TIME * 2.8) * 0.16);
	float arc = 1.0 - smoothstep(0.065, 0.25, abs(length(p * vec2(0.9, 1.21)) - 0.58));
	float tail = smoothstep(-0.20, 0.41, p.x) * (1.0 - smoothstep(0.90, 2.72, p.x))
		* (1.0 - smoothstep(0.03, 0.32, trail));
	float coverage = max(arc * (0.60 + eddy * 0.38), tail * (0.46 + swirl * 0.41));
	if (coverage < 0.57) {
		discard;
	}
	ALBEDO = mix(vec3(0.37, 0.54, 0.52), vec3(0.76, 0.82, 0.75), smoothstep(0.58, 0.93, coverage));
	ROUGHNESS = 0.67;
}
