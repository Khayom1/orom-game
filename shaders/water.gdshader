shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;
uniform sampler2D photograph : source_color, filter_linear_mipmap, repeat_enable;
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
vec2 ripple_slope(vec2 p, vec4 data) {
    vec2 offset = p - data.xy;
    float r = length(offset);
    float t = data.z;
    float front = r - t * 1.45;
    float envelope = exp(-front * front * 3.0 - t * 0.75) / (1.0 + r * 0.35);
    return offset / max(r, 0.08) * cos(front * 13.0) * envelope * data.w * 0.20;
}
float swell(vec2 p, float t) {
    return (sin(dot(p, vec2(1.6, 1.0)) + t * 0.75) * 0.019 +
            sin(dot(p, vec2(-0.8, 2.4)) + t * 0.97) * 0.011) * breeze;
}
vec2 panorama_uv(vec3 d) {
    vec3 v = normalize(d);
    return vec2(fract(atan(v.x, -v.z) / TAU + 0.5), acos(clamp(v.y, -1.0, 1.0)) / PI);
}
void vertex() {
    vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    VERTEX.y += swell(p.xz, clock_seconds);
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
    vec2 p = world_pos.xz;
    float t = clock_seconds;
    vec2 grad = vec2(0.0);
    grad += cos(dot(p, vec2(1.6, 1.0)) + t * 0.75) * vec2(1.6, 1.0) * 0.019 * breeze;
    grad += cos(dot(p, vec2(-0.8, 2.4)) + t * 0.97) * vec2(-0.8, 2.4) * 0.011 * breeze;
    grad += cos(dot(p, vec2(7.2, -4.4)) + t * 1.4) * vec2(0.014, -0.009) * breeze;
    grad += ripple_slope(p, impulse_0) + ripple_slope(p, impulse_1);
    grad += ripple_slope(p, impulse_2) + ripple_slope(p, impulse_3);
    grad += ripple_slope(p, impulse_4) + ripple_slope(p, impulse_5);
    grad += ripple_slope(p, impulse_6) + ripple_slope(p, impulse_7);
    vec3 view_dir = normalize(CAMERA_POSITION_WORLD - world_pos);
    float distance_to_eye = length(CAMERA_POSITION_WORLD - world_pos);
    grad *= 1.0 - smoothstep(25.0, 85.0, distance_to_eye);
    vec3 normal = normalize(vec3(-grad.x, 1.0, -grad.y));
    vec3 ray = reflect(-view_dir, normal);
    vec3 reflection = textureLod(photograph, panorama_uv(ray), 0.8 + smoothstep(12.0, 65.0, distance_to_eye) * 1.4).rgb;
    float fresnel = 0.025 + 0.975 * pow(1.0 - max(dot(normal, view_dir), 0.0), 5.0);
    vec3 shallow = vec3(0.035, 0.14, 0.125);
    vec3 deep = vec3(0.025, 0.075, 0.085);
    float shore = 1.1 + sin(p.x * 0.47) * 0.58 + sin(p.x * 1.12) * 0.18;
    float depth = max(0.0, (shore - p.y) * 0.16);
    vec3 body = mix(shallow, deep, smoothstep(0.1, 2.2, depth));
    vec3 color = mix(body, reflection * 0.92, clamp(0.38 + fresnel * 0.62, 0.0, 1.0));
    vec3 horizon = textureLod(photograph, panorama_uv(vec3(ray.x, 0.025, ray.z)), 2.0).rgb;
    float foam = (1.0 - smoothstep(0.04, 0.19, depth)) * smoothstep(0.0, 0.025, depth);
    foam *= pow(sin(p.y * 8.0 + t * 0.8 + sin(p.x * 2.0)) * 0.5 + 0.5, 6.0) * 0.28;
    color = mix(color, vec3(0.68, 0.74, 0.68), foam);
    ALBEDO = mix(color, horizon, smoothstep(95.0, 170.0, distance_to_eye) * 0.62);
}
