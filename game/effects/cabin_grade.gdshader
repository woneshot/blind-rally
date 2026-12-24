shader_type canvas_item;

// A restrained display-space grade; UV is local to each viewport overlay.
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float grade_strength : hint_range(0.0, 1.0) = 0.72;
uniform float motion : hint_range(0.0, 1.0) = 0.0;
uniform float protect_book : hint_range(0.0, 1.0) = 0.0;
uniform vec2 motion_direction = vec2(0.0);
uniform float edge_strength : hint_range(0.0, 0.12) = 0.059;

void fragment() {
    vec3 source = texture(screen_texture, SCREEN_UV).rgb;
    // Radial streaks are restricted to the periphery and remain inside each seat.
    vec2 radial = UV - vec2(0.5, 0.47);
    float peripheral = smoothstep(0.22, 0.60, length(radial));
    float book_area = smoothstep(0.47, 0.64, UV.y) * smoothstep(0.08, 0.30, UV.x) * (1.0 - smoothstep(0.91, 0.99, UV.x));
    peripheral *= 1.0 - protect_book * book_area;
    vec2 panel_scale = vec2(dFdx(SCREEN_UV.x) / max(dFdx(UV.x), 0.000001), dFdy(SCREEN_UV.y) / max(dFdy(UV.y), 0.000001));
    vec2 direction = (radial + motion_direction * 0.25) * motion * peripheral * 0.075 * panel_scale;
    vec2 lo = SCREEN_UV - UV * panel_scale + SCREEN_PIXEL_SIZE;
    vec2 hi = SCREEN_UV + (vec2(1.0) - UV) * panel_scale - SCREEN_PIXEL_SIZE;
    vec3 streak = (texture(screen_texture, clamp(SCREEN_UV - direction, lo, hi)).rgb
        + texture(screen_texture, clamp(SCREEN_UV - direction * 0.5, lo, hi)).rgb
        + source
        + texture(screen_texture, clamp(SCREEN_UV + direction * 0.5, lo, hi)).rgb
        + texture(screen_texture, clamp(SCREEN_UV + direction, lo, hi)).rgb) * 0.2;
    source = mix(source, streak, peripheral * motion);
    float luminance = dot(source, vec3(0.2126, 0.7152, 0.0722));
    float shadows = 1.0 - smoothstep(0.08, 0.55, luminance);
    float highlights = smoothstep(0.42, 0.95, luminance);
    float contrast = (smoothstep(0.0, 1.0, luminance) - luminance) * 0.22;
    vec3 graded = source + contrast;
    graded += vec3(-0.013, 0.003, 0.021) * shadows;
    graded += vec3(0.026, 0.010, -0.013) * highlights;
    // Soft spill from nearby highlights. Fade the taps at the split seam.
    vec2 tap = SCREEN_PIXEL_SIZE * 2.8;
    vec3 surround = (
        texture(screen_texture, SCREEN_UV + vec2(tap.x, 0.0)).rgb
        + texture(screen_texture, SCREEN_UV - vec2(tap.x, 0.0)).rgb
        + texture(screen_texture, SCREEN_UV + vec2(0.0, tap.y)).rgb
        + texture(screen_texture, SCREEN_UV - vec2(0.0, tap.y)).rgb) * 0.25;
    float near_edge = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y));
    vec3 spill = max(surround - vec3(0.74), vec3(0.0));
    graded += spill * vec3(0.23, 0.19, 0.14) * smoothstep(0.008, 0.025, near_edge);
    vec2 edge_uv = (UV - vec2(0.5)) * 2.0;
    float edge = smoothstep(0.42, 1.35, dot(edge_uv, edge_uv));
    graded *= 1.0 - edge_strength * edge;
    COLOR = vec4(mix(source, clamp(graded, vec3(0.0), vec3(1.0)), grade_strength), 1.0);
}
