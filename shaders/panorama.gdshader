shader_type sky;
uniform sampler2D photograph : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D light_probe : filter_linear_mipmap, repeat_enable;
void sky() {
    if (AT_CUBEMAP_PASS) {
        COLOR = texture(light_probe, vec2(fract(SKY_COORDS.x + 0.5), SKY_COORDS.y)).rgb * 0.65;
    } else {
        COLOR = texture(photograph, vec2(fract(SKY_COORDS.x + 0.5), SKY_COORDS.y)).rgb;
    }
}
