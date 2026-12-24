shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float dirt : hint_range(0.0, 1.0);
uniform float splash_side = 0.0;
uniform float rain : hint_range(0.0, 1.0) = 0.0;
uniform float water_phase = 0.0;
uniform float pebble_seq = 0.0;
uniform float spray : hint_range(0.0, 1.0);
uniform float seconds;
uniform float crack : hint_range(0.0, 1.0);
uniform float washer : hint_range(0.0, 1.0);
uniform float wiper : hint_range(0.0, 1.0);
uniform sampler2D through_glass : hint_screen_texture, filter_linear, repeat_disable;

void vertex() {
	VERTEX.x *= mix(0.85, 1.0, UV.y);
}

vec2 hash2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(43.17, 17.71)), dot(p, vec2(21.21, 71.12)))) * 43758.545);
}

float droplets(vec2 p, float amount, float stretch) {
	vec2 cell = floor(p);
	vec2 seed = hash2(cell);
	vec2 diff = fract(p) - mix(vec2(0.18), vec2(0.82), seed);
	diff.x *= stretch;
	float radius = mix(0.06, 0.28, seed.y) * smoothstep(0.0, 0.55, amount);
	return (1.0 - smoothstep(radius * 0.68, radius + 0.035, length(diff))) * step(seed.x * 0.8, amount);
}

float fracture_line(vec2 p, vec2 a, vec2 b) {
	vec2 line = b - a;
	float t = clamp(dot(p - a, line) / dot(line, line), 0.0, 1.0);
	return 1.0 - smoothstep(0.0005, 0.0022, length(p - a - t * line));
}

float fractures(vec2 p) {
	vec2 hub = vec2(0.75, 0.68);
	float marks = 0.0;
	for (int i = 0; i < 7; i++) {
		vec2 noise = hash2(vec2(float(i), 43.0));
		float angle = float(i) * 0.8976 + noise.x * 0.32;
		vec2 dir = vec2(cos(angle), sin(angle));
		vec2 tip = hub + dir * mix(0.053, 0.30, noise.y) * crack;
		vec2 bend = mix(hub, tip, 0.57) + vec2(-dir.y, dir.x) * 0.015;
		marks = max(marks, fracture_line(p, hub, bend));
		marks = max(marks, fracture_line(p, bend, tip));
		marks = max(marks, fracture_line(p, bend, bend + dir * 0.06 * crack + vec2(dir.y, -dir.x) * 0.033));
	}
	return marks;
}

void fragment() {
	vec2 glass_uv = UV;
	float grazing = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.0);
	float tint = 0.015 + (1.0 - smoothstep(0.04, 0.44, glass_uv.y)) * 0.045 + grazing * 0.037;
	vec3 sky_reflection = mix(vec3(0.43, 0.56, 0.60), vec3(0.57, 0.70, 0.73), 1.0 - glass_uv.y);
	if (dirt + spray + rain + crack + washer + wiper + pebble_seq < 0.003) {
		ALBEDO = sky_reflection;
		ALPHA = tint;
	} else {
		float smudge = droplets(glass_uv * vec2(21.0, 10.0), dirt, 1.15);
		float fine = droplets(glass_uv * vec2(63.0, 31.0), dirt, 1.0);
		float side_mask = mix(1.0, (1.0 - smoothstep(0.22, 0.68, glass_uv.x)), step(splash_side, -0.5));
		side_mask *= mix(1.0, smoothstep(0.32, 0.78, glass_uv.x), step(0.5, splash_side));
		float moving_water = max(spray * side_mask, rain);
		float water = droplets(glass_uv * vec2(34.0, 10.0) - vec2(0.0, water_phase), moving_water, 1.7);
		float runnels = droplets(glass_uv * vec2(52.0, 4.0) - vec2(0.0, water_phase * 0.62), moving_water, 3.6) * 0.55;
		water = max(water, runnels);
		vec2 washer_origin = vec2(0.47, 0.99);
		vec2 from_nozzle = (glass_uv - washer_origin) * vec2(1.3, 0.7);
		float blade_arc = atan(from_nozzle.x, -from_nozzle.y);
		float sweep = sin(wiper * 3.141593);
		float film = droplets(glass_uv * vec2(63.0, 36.0) + vec2(seconds * 0.2, -seconds * 1.3), washer, 0.72);
		film *= smoothstep(0.08, 0.3, glass_uv.y) * (1.0 - smoothstep(0.36, 0.81, abs(blade_arc)));
		float wet_wake = (1.0 - smoothstep(0.011, 0.057, abs(blade_arc - mix(1.14, -0.77, sweep)))) * sin(wiper * 3.141593);
		float glass_chip = 0.0;
		if (crack > 0.01) {
			glass_chip = fractures(UV) * crack;
		}
		// One small persistent chip at a deterministic position after each stone strike.
		if (pebble_seq > 0.5) {
			vec2 chip_center = mix(vec2(0.27, 0.27), vec2(0.73, 0.58), hash2(vec2(pebble_seq, 19.0)));
			vec2 chip_delta = glass_uv - chip_center;
			float pit = 1.0 - smoothstep(0.0018, 0.0045, length(chip_delta));
			float rays = max(fracture_line(glass_uv, chip_center + vec2(-0.008, 0.0), chip_center + vec2(0.008, 0.0)), fracture_line(glass_uv, chip_center + vec2(0.0, -0.007), chip_center + vec2(0.0, 0.007)));
			glass_chip = max(glass_chip, max(pit, rays * 0.65));
		}
		float droplet = max(water, film * washer);
		vec2 warp = vec2(sin(glass_uv.x * 234.0), cos(glass_uv.y * 217.0)) * (0.004 * droplet + 0.007 * wet_wake);
		vec3 refracted = texture(through_glass, SCREEN_UV + warp).rgb;
		vec3 spray_tint = mix(refracted, vec3(0.72, 0.83, 0.84), 0.18 + 0.44 * droplet);
		vec3 mud_tint = vec3(0.17, 0.105, 0.052);
		float dirt_alpha = dirt * (0.16 + (0.78 * smudge + 0.27 * fine) * (1.0 - wet_wake));
		float water_alpha = moving_water * (0.10 + 0.72 * water) + film * washer * 0.64 + wet_wake * 0.32;
		ALBEDO = mix(mix(mud_tint, spray_tint, water_alpha / max(0.001, water_alpha + dirt_alpha)),
			vec3(0.78, 0.88, 0.90), glass_chip);
		ALPHA = clamp(dirt_alpha + water_alpha + glass_chip * 0.87 + tint, 0.0, 0.98);
	}
}
