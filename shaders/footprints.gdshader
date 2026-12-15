shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled;
uniform float elapsed;
uniform float rain;
varying float fade;
varying float side;

void vertex() {
    float age = max(0.0, elapsed - INSTANCE_CUSTOM.x);
    fade = INSTANCE_CUSTOM.z * (1.0 - smoothstep(1.5, INSTANCE_CUSTOM.y, age));
    side = INSTANCE_CUSTOM.w;
}

void fragment() {
    vec2 p = UV * 2.0 - 1.0;
    p.x *= side;
    float toe = length((p - vec2(0.0, -0.30)) * vec2(1.29, 1.75));
    float heel = length((p - vec2(-0.10, 0.52)) * vec2(1.65, 2.97));
    float waist = length((p - vec2(-0.32, 0.13)) * vec2(2.67, 2.18));
    float dist = min(min(toe, heel), waist);
    float grooves = smoothstep(0.10, 0.68, cos((p.y + abs(p.x) * 0.125) * 39.0));
    float print_mask = (1.0 - smoothstep(0.70, 1.13, dist)) * (0.89 - 0.38 * grooves);
    float rim = smoothstep(0.79, 1.02, dist) * (1.0 - smoothstep(1.02, 1.19, dist));
    ALBEDO = mix(vec3(0.048, 0.031, 0.02), vec3(0.39, 0.29, 0.19), rim);
    ALPHA = fade * (0.58 * print_mask + 0.15 * rim) * (1.0 - rain * 0.54);
}
