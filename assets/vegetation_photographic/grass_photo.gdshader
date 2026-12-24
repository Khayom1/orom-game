shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, alpha_to_coverage;
#include "res://assets/yozgand_real/foliage_wind.gdshaderinc"
uniform sampler2D grass_atlas : source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D grass_far_portraits : source_color,filter_linear_mipmap_anisotropic,repeat_disable;
varying float blade_height;
void vertex(){
 blade_height=max(0.,VERTEX.y);
 // Single GPU movement only: root fixed, free leaf tips follow local breeze.
 VERTEX.xz+=regional_breeze(MODEL_MATRIX,TIME,smoothstep(.035,.30,VERTEX.y),.028);
}
void fragment(){
 bool portrait=UV2.x>.5;
 vec4 scan=portrait?texture(grass_far_portraits,UV):texture(grass_atlas,UV);
 ALPHA=scan.a;
 float footprint=max(length(dFdx(UV)),length(dFdy(UV)));
 ALPHA_SCISSOR_THRESHOLD=mix(.36,.24,smoothstep(.003,.015,footprint));
 ALPHA_ANTIALIASING_EDGE=.18;
 ALPHA_TEXTURE_COORDINATE=UV*vec2(portrait?textureSize(grass_far_portraits,0):textureSize(grass_atlas,0));
 // The measured diffuse image supplies individual grass blades and seed tips.
 // Reuse the existing instance variation, never an unlit/emissive grass card.
 vec3 tint=OUTPUT_IS_SRGB?COLOR.rgb:pow(max(COLOR.rgb,vec3(.001)),vec3(2.2));
 ALBEDO=scan.rgb*mix(vec3(1.),tint,.68);
 ROUGHNESS=.91;
 SPECULAR=.14;
 BACKLIGHT=ALBEDO*.12*smoothstep(.025,.30,blade_height);
 AO=mix(.82,1.,smoothstep(.0,.14,blade_height));
}
