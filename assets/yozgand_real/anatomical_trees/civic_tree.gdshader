shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, alpha_to_coverage;
#include "res://assets/yozgand_real/foliage_wind.gdshaderinc"
uniform sampler2D tree_atlas : source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform float wind=1.0;
varying float mobility;
void vertex(){
 mobility=step(.75,UV2.x);
 float anchor=smoothstep(.36,2.2,VERTEX.y);
 VERTEX.xz+=regional_breeze(MODEL_MATRIX,TIME,mobility*anchor,.036*clamp(wind,0.,1.85));
}
void fragment(){
 vec4 texel=texture(tree_atlas,UV);
 vec3 pigment=OUTPUT_IS_SRGB?COLOR.rgb:pow(max(COLOR.rgb,vec3(.0001)),vec3(2.2));
 ALBEDO=texel.rgb*pigment;
 ALPHA=texel.a*COLOR.a;
 ALPHA_SCISSOR_THRESHOLD=.32;
 ALPHA_ANTIALIASING_EDGE=.16;
 ALPHA_TEXTURE_COORDINATE=UV*vec2(textureSize(tree_atlas,0));
 ROUGHNESS=mix(.96,.88,mobility);
 SPECULAR=mix(.12,.18,mobility);
 BACKLIGHT=ALBEDO*.075*mobility;
}
