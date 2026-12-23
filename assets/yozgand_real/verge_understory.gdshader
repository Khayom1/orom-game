shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://assets/yozgand_real/foliage_wind.gdshaderinc"
uniform bool preserve_verge_distance_fade=true;
varying vec3 leaf_normal;
varying vec3 pigment;
varying float height_m;
void vertex(){
 vec3 w=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 height_m=VERTEX.y;
 // Existing understory range behavior remains precisely as authored;
 // shared sedges/corridor blades do not acquire an extra distance fade.
 if(preserve_verge_distance_fade){
  float fade=1.-smoothstep(53.,92.,distance(w.xz,CAMERA_POSITION_WORLD.xz));
  VERTEX.y=(VERTEX.y+.04)*fade-.04;
 }
 VERTEX.xz+=regional_breeze(MODEL_MATRIX,TIME,smoothstep(.04,.47,VERTEX.y),.028);
 pigment=COLOR.rgb;
 leaf_normal=normalize(MODELVIEW_NORMAL_MATRIX*NORMAL);
}
void fragment(){
 NORMAL=normalize(leaf_normal);
 vec3 c=OUTPUT_IS_SRGB?pigment:pow(max(pigment,vec3(.001)),vec3(2.2));
 ALBEDO=c;
 float upper=smoothstep(.02,.50,height_m);
 ROUGHNESS=mix(.955,.86,upper);
 SPECULAR=mix(.13,.18,upper);
 BACKLIGHT=c*.075*upper;
 // Root shadow is local ambient occlusion only, not a dark painted circle.
 AO=mix(.86,1.,smoothstep(-.03,.22,height_m));
}
