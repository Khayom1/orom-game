shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform vec4 srgb_tint[32];
uniform vec4 linear_tint[32];
uniform vec4 finish[32];
uniform vec4 coat[32];
varying flat vec3 v_tint;
varying flat vec4 v_finish;
varying flat float v_coat_r;
void vertex(){
 int i=clamp(int(UV.x+.5),0,31);
 v_tint=OUTPUT_IS_SRGB?srgb_tint[i].rgb:linear_tint[i].rgb;
 v_finish=finish[i];
 v_coat_r=coat[i].x;
}
void fragment(){
 ALBEDO=v_tint; METALLIC=v_finish.x; ROUGHNESS=v_finish.y; SPECULAR=v_finish.z;
 CLEARCOAT=v_finish.w;CLEARCOAT_ROUGHNESS=v_coat_r;
}
