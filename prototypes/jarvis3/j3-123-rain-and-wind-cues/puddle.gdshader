shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, fog_disabled;
uniform sampler2D ripple_tile : repeat_enable, filter_linear_mipmap;
uniform sampler2D foam_tile : repeat_enable, filter_linear_mipmap;
uniform float wetness = 0.0;
uniform float gust = 0.0;
uniform float clock_s = 0.0;
uniform vec2 center;
uniform vec2 axes;
uniform vec4 dry_clay : source_color = vec4(0.35, 0.29, 0.22, 1.0);
varying vec2 xz;
void vertex() {
    xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}
void fragment() {
    vec2 uv = xz * 0.71 - vec2(0.8, 0.6) * clock_s * (0.006+0.026*gust);
    vec2 n = texture(ripple_tile, uv).rg * 2.0 - 1.0;
    float foam = texture(foam_tile, uv).r;
    float radius = length((xz-center)/axes);
    float seal = 1.0 - smoothstep(0.78, 1.0, radius);
    vec3 shallow = vec3(0.092,0.19,0.168) + n.x*0.046 + n.y*0.021 + foam*0.034;
    vec3 damp = dry_clay.rgb * 0.74;
    vec3 fill = mix(damp, shallow, seal * wetness);
    ALBEDO = mix(dry_clay.rgb, fill, wetness);
}
