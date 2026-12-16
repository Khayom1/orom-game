shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;
uniform float clip_ring = 0.0;
uniform vec2 center;
uniform vec2 axes;
varying vec2 xz;
void vertex() {
    xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}
void fragment() {
    if (clip_ring > 0.5 && length((xz-center)/axes) > 0.980) {
        discard;
    }
    ALBEDO = COLOR.rgb;
    ALPHA = COLOR.a;
}
