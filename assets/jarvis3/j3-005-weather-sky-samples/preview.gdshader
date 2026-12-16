shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D detail_a : source_color, repeat_disable, filter_linear;
uniform sampler2D detail_b : source_color, repeat_disable, filter_linear;
void fragment() {
    vec3 sky = texture(detail_a, UV).rgb;
    vec4 cloud = texture(detail_b, UV);
    ALBEDO = mix(sky, mix(sky, vec3(0.86, 0.89, 0.92), 0.54), cloud.a);
}
