shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;
#include "res://shaders/shore.gdshaderinc"
uniform float water_clip = 0.0;
uniform float level = 0.0;
varying vec3 world;
void vertex() {
    world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
    // Radius can overlap the bank. The observed centre is always supported;
    // clip the rendered tail conservatively at the hydrostatic edge.
    if (water_clip > 0.5 && level - bank_height(world.xz) < 0.018) {
        discard;
    }
    ALBEDO = COLOR.rgb;
    ALPHA = COLOR.a;
}
