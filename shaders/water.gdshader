shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, fog_disabled;
#include "res://shaders/shore.gdshaderinc"
#include "res://shaders/lake_sky.gdshaderinc"
uniform sampler2D bed : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float rain = 0.0;
uniform vec4 impulse_0 = vec4(0.0, 0.0, 100.0, 0.0);
uniform vec4 impulse_1 = vec4(0.0, 0.0, 100.0, 0.0);
uniform vec4 impulse_2 = vec4(0.0, 0.0, 100.0, 0.0);
uniform vec4 impulse_3 = vec4(0.0, 0.0, 100.0, 0.0);
uniform vec4 impulse_4 = vec4(0.0, 0.0, 100.0, 0.0);
uniform vec4 impulse_5 = vec4(0.0, 0.0, 100.0, 0.0);
uniform vec4 impulse_6 = vec4(0.0, 0.0, 100.0, 0.0);
uniform vec4 impulse_7 = vec4(0.0, 0.0, 100.0, 0.0);
uniform float clock_seconds = 0.0;
uniform float breeze = 0.6;
varying vec3 world_pos;
float wave_filter(float phase) {
    // Suppress a normal wave before it becomes narrower than a few pixels.
    // World-distance fading alone does not account for grazing-angle foreshortening.
    return 1.0 - smoothstep(0.65, 2.7, fwidth(phase));
}
vec2 ripple_slope(vec2 p, vec4 data) {
    if (data.w <= 0.0001 || data.z > 8.0) {
        return vec2(0.0);
    }
    vec2 offset = p - data.xy;
    float r = length(offset);
    float t = data.z;
    float front = r - t * 1.45;
    float envelope = exp(-front * front * 3.0 - t * 0.75) / (1.0 + r * 0.35);
    float phase = front * 13.0;
    return offset / max(r, 0.08) * cos(phase) * wave_filter(phase) * envelope * data.w * 0.20;
}
#include "res://shaders/lake_motion.gdshaderinc"
void vertex() {
    vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    VERTEX.y += swell(p.xz, clock_seconds) + swash(p.xz, clock_seconds, breeze);
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
    vec2 p = world_pos.xz;
    float t = clock_seconds;
    float warp_a = dot(p, vec2(0.21, -0.17)) + t * 0.12;
    float warp_b = dot(p, vec2(-0.13, 0.23)) - t * 0.09;
    float phase_a = dot(p, vec2(1.6, 1.0)) + t * 0.75 + sin(warp_a) * 0.75;
    float phase_b = dot(p, vec2(-0.8, 2.4)) + t * 0.97 + sin(warp_b) * 0.85;
    float phase_c = dot(p, vec2(7.2, -4.4)) + t * 1.4 + sin(warp_a) * 0.55 - sin(warp_b) * 0.35;
    vec2 grad = vec2(0.0);
    vec2 direction_a = vec2(1.6, 1.0) + cos(warp_a) * vec2(0.21, -0.17) * 0.75;
    vec2 direction_b = vec2(-0.8, 2.4) + cos(warp_b) * vec2(-0.13, 0.23) * 0.85;
    grad += cos(phase_a) * direction_a * 0.019 * breeze * wave_filter(phase_a);
    grad += cos(phase_b) * direction_b * 0.011 * breeze * wave_filter(phase_b);
    grad += cos(phase_c) * vec2(0.010, -0.006) * breeze * wave_filter(phase_c);
    grad += ripple_slope(p, impulse_0) + ripple_slope(p, impulse_1);
    grad += ripple_slope(p, impulse_2) + ripple_slope(p, impulse_3);
    grad += ripple_slope(p, impulse_4) + ripple_slope(p, impulse_5);
    grad += ripple_slope(p, impulse_6) + ripple_slope(p, impulse_7);
    vec3 view_dir = normalize(CAMERA_POSITION_WORLD - world_pos);
    float distance_to_eye = length(CAMERA_POSITION_WORLD - world_pos);
    grad *= 1.0 - smoothstep(25.0, 85.0, distance_to_eye);
    float d = p.y - coast(p.x);
    float depth = max(0.0, world_pos.y - bank_height(p));
    // Approach, crest and draw-down share the actual vertex displacement.
    float breaking = smoothstep(-4.2, -0.35, d);
    grad.y += breaking * 0.078 * cos(t * 1.49 - d * 1.92 + sin(p.x * 0.73 + t * 0.25) * 0.60);
    vec3 chop = texture(field, p * 0.087 + drift * 2.0).rgb;
    vec3 secondary = texture(field, p.yx * 0.121 - drift * 2.2).rgb;
    grad += (chop.rg + secondary.gr - 1.0) * (0.085 * breeze + 0.025) *
        (1.0 - smoothstep(9.0, 70.0, distance_to_eye));
    grad += (vec2(chop.b, secondary.b) - 0.5) * (0.066 * rain);
    vec3 normal = normalize(vec3(-grad.x, 1.0, -grad.y));
    vec3 ray = reflect(-view_dir, normal);
    vec3 reflection = lit_sky(ray, vec3(0.0), true);
    float fresnel = 0.025 + 0.975 * pow(1.0 - clamp(dot(normal, view_dir), 0.0, 1.0), 5.0);
    float light = (0.065 + 0.935 * sky_state.x) * (1.0 - sky_state.z * 0.56);
    vec3 shallows = texture(bed, p * 0.263 + grad * 0.16).rgb * vec3(0.78, 0.92, 0.84);
    shallows *= 0.9 + 0.21 * smoothstep(0.45, 0.87, chop.r + secondary.g - 0.42);
    vec3 body = mix(shallows, vec3(0.032, 0.175, 0.143), smoothstep(0.0, 0.55, depth));
    body = mix(body, vec3(0.018, 0.072, 0.093), smoothstep(0.48, 2.7, depth));
    vec3 color = mix(body * light, reflection, clamp(0.08 + fresnel * 0.84 + 0.14 * smoothstep(0.13, 0.96, depth), 0.0, 1.0));
    float foam = 1.0 - smoothstep(0.012, 0.066, depth + (chop.g - 0.5) * 0.042);
    float crests = smoothstep(0.046, 0.097, world_pos.y) * (1.0 - smoothstep(0.12, 0.35, depth));
    foam = max(foam, crests * 0.72) * smoothstep(0.24, 0.83, secondary.g + 0.31 * chop.b);
    color = mix(color, vec3(0.81, 0.88, 0.84) * light, foam * 0.58);
    // Clear weather retains the original operation order and skips all
    // weather blending. Both controls are constant across the water draw.
    if (mist == 0.0 && rain == 0.0) {
        float air = 1.0 - exp(-distance_to_eye * (0.0018 + mist * 0.061 + rain * 0.011));
        color = mix(color, lake_horizon() * 0.79, air);
    } else {
        float clear_air = 1.0 - exp(-distance_to_eye * 0.0018);
        color = mix(color, lake_horizon() * 0.79, clear_air);
        if (weather_haze.a > 0.0) {
            float weather_extinction = max(0.0, mist * 0.071 + rain * 0.012);
            float weather_air = 1.0 - exp(-distance_to_eye * weather_extinction);
            color = mix(color, weather_haze.rgb, weather_air);
        }
    }
    // Blend to the same geometric horizon as the sky, never back to the raw
    // old photograph (which contained foreground trees and baked sunlight).
    // The distant sky contributes nothing inside95m. Hoist its angular
    // derivatives before the varying-distance branch, then skip only the
    // derivative-free lighting and explicit-LOD samples with zero weight.
    vec3 distant_ray = -view_dir;
    vec3 distant_folded = vec3(distant_ray.x, abs(distant_ray.y), distant_ray.z);
    vec2 distant_uv = ridge_uv(distant_folded);
    float distant_lod = ridge_reflection_lod(distant_uv);
    float distant_weight = smoothstep(95.0, 205.0, distance_to_eye);
    ALBEDO = color;
    if (distant_weight > 0.0) {
        vec4 distant_land = ridge_sample_lod(distant_folded, distant_uv, distant_lod);
        vec3 distant = lit_sky_prepared(distant_ray, vec3(0.0), true, distant_land);
        ALBEDO = mix(color, distant, distant_weight);
    }
}
