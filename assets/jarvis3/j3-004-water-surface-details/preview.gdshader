shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D detail_a : repeat_enable, filter_linear;
uniform sampler2D detail_b : repeat_enable, filter_linear;
void fragment() {
    vec3 n = normalize(texture(detail_a, UV * 3.0).rgb * 2.0 - 1.0);
    float f = texture(detail_b, UV * 3.0).r;
    float reflection = clamp(dot(n, normalize(vec3(0.45, -0.25, 0.6))), 0.0, 1.0);
    ALBEDO = mix(vec3(0.032, 0.18, 0.24) + reflection * 0.13, vec3(0.84, 0.88, 0.83), f * 0.65);
}
