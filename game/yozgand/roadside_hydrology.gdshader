shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://game/yozgand/roadside_hydro_ground_reference.gdshaderinc"
varying vec2 local_xz;
void vertex(){local_xz=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;}
void fragment(){
 float pigment=COLOR.r;
 float fade=COLOR.g;
 float wetness=COLOR.b;
 float particle=COLOR.a;
 vec3 shade=vec3(0.);
 float rough=.95;
 float glint=.18;
 if(particle<.29){
  // Pebbles share this surface and one conditioned material.
  vec3 pebble=mix(vec3(.267,.263,.221),vec3(.521,.467,.367),pigment);
  shade=pebble*(.79+.25*fade);
 }else if(particle<.72){
  vec3 reed=mix(vec3(.287,.300,.156),vec3(.609,.533,.325),wetness);
  shade=mix(reed*.55,reed*1.11,smoothstep(.02,.94,pigment))+.10*fade;
 }else{
  vec3 original=orom_route_topsoil(local_xz);
  // The warped width and end face fade to the same terrain color. A fixed
  // low film appears only on the documented Chorsu feature, not the dry motif.
  vec3 grit=texture(aggregate_tile,local_xz*.87+vec2(.18,.34)).rgb;
  float chop=(grit.g-.50)*.17+(grit.r-.50)*.13;
  float co=clamp(pigment+chop*fade,0.,1.);
  float berm=smoothstep(.075,.27,co)*(1.-smoothstep(.33,.56,co))*fade;
  float bank=smoothstep(.17,.67,co)*fade;
  float film=smoothstep(.820,.979,co)*fade*smoothstep(.4,.95,wetness);
  vec3 drybank=vec3(.479,.397,.290)+vec3(.9,.86,.68)*chop;
  vec3 seasonal=vec3(.349,.358,.205)+vec3(.8,1.,.6)*chop;
  vec3 loam=vec3(.208,.201,.155)+vec3(.72,.64,.52)*chop;
  vec3 soil=mix(original,drybank,bank*.66);
  soil=mix(soil,seasonal,berm*mix(.32,.72,wetness));
  soil=mix(soil,loam,smoothstep(.37,.85,co)*fade*mix(.53,.89,wetness));
  // Submerged low-frequency variation, not an animated flow direction.
  vec3 still=mix(vec3(.141,.194,.169),vec3(.259,.289,.207),.44+(grit.r-.5)*.55);
  shade=mix(soil,still,film*.91);
  rough=mix(.94,.39,film);
  glint=mix(.17,.42,film);
 }
 ALBEDO=orom_route_color(shade);
 ROUGHNESS=rough;
 SPECULAR=glint;
}
