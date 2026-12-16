shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, fog_disabled;
#include "res://shaders/shore.gdshaderinc"
uniform sampler2D detail_normal : repeat_enable, filter_linear_mipmap;
uniform sampler2D detail_foam : repeat_enable, filter_linear_mipmap;
uniform float level = 0.0;
uniform float seconds = 0.0;
varying vec3 world;

void vertex() {
    world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
    vec2 p = world.xz;
    float depth = level - bank_height(p);
    vec2 uv = p * 0.39 + vec2(0.009, 0.019) * seconds;
    vec3 crest = texture(detail_normal, uv).rgb * 2.0 - 1.0;
    float foam_tile = texture(detail_foam, uv).r;
    float wash = swash(p, seconds, 0.24);
    float shallows = 1.0 - smoothstep(0.03, 0.96, depth);
    float sand_foam = (1.0 - smoothstep(0.025, 0.13, depth + wash * 0.20)) * foam_tile;
    vec3 water = mix(vec3(0.047, 0.19, 0.22), vec3(0.27, 0.46, 0.37), shallows);
    water += crest.x * 0.025 + crest.y * 0.014;
    ALBEDO = mix(water, vec3(0.72, 0.81, 0.71), sand_foam*0.39);
}
