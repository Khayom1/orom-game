shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// One camera-local batch. Rebase from world coordinates to avoid rain following
// a moving observer. The same wind that bends the reeds tilts the streaks.
uniform float speed = 1.0;
uniform float amount = 0.0;
uniform float breeze = 0.0;
uniform float daylight = 1.0;
uniform vec3 anchor;
varying float opacity;

void vertex() {
    vec3 seed = INSTANCE_CUSTOM.xyz;
    float t = speed * (0.84 + seed.x * 0.27) * 11.0;
    vec3 box = vec3(22.0, 13.0, 22.0);
    vec3 pos = seed * box + vec3(t * breeze * 0.22, -t, t * breeze * 0.08);
    pos = mod(pos - anchor + box * 0.5, box) - box * 0.5 + anchor;
    float length_factor = 0.16 + 0.13 * INSTANCE_CUSTOM.w;
    vec3 tilt = vec3(-breeze * 0.22, 1.0, -breeze * 0.08);
    pos += tilt * VERTEX.y * length_factor + INV_VIEW_MATRIX[0].xyz * VERTEX.x * 0.014;
    opacity = smoothstep(0.48, 2.1, distance(pos, CAMERA_POSITION_WORLD)) *
        (1.0 - smoothstep(8.0, 11.0, distance(pos.xz, anchor.xz))) *
        smoothstep(-0.06, 0.14, pos.y);
    float cabin_x = abs(mod(pos.x, 10.0) - 5.0);
    if (abs(pos.x + 5.0) < 15.0 && cabin_x < 4.45 && pos.z > 15.78 && pos.z < 24.99 && pos.y < 5.1) {
        opacity = 0.0;
    }
    VERTEX = pos - anchor;
}

void fragment() {
    ALBEDO = mix(vec3(0.14, 0.21, 0.31), vec3(0.78, 0.87, 0.92), daylight);
    ALPHA = amount * opacity * (1.0 - abs(UV.y * 2.0 - 1.0)) * 0.52;
}
