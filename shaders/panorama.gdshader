shader_type sky;
#include "res://shaders/lake_sky.gdshaderinc"
uniform sampler2D photograph : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D light_probe : filter_linear_mipmap, repeat_enable;
void sky() {
    if (AT_CUBEMAP_PASS) {
        COLOR = landscape_light(textureLod(light_probe, panorama_uv(EYEDIR), 3.0).rgb) * 0.45;
    } else {
        COLOR = lit_sky(EYEDIR, textureLod(photograph, panorama_uv(EYEDIR), 0.0).rgb, false);
    }
}
