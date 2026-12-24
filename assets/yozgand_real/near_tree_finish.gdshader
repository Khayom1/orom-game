shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, alpha_to_coverage;
#include "res://assets/yozgand_real/foliage_wind.gdshaderinc"
#include "res://game/yozgand/walkway_relief.gdshaderinc"
uniform sampler2D leaf_atlas : source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D orchard_photo_sprays : source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D bark_photo_strip : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
// UV2.x<0 is physical bark arc length; y is along the branch in metres.
// UV2.x=1 is actual original leaf alpha card; 2 opaque canopy nucleus,
// 4 orchard fruit. No material sorting or split surface.
void vertex(){
 float leaf=max(step(.5,UV2.x),0.);
 float anchor=smoothstep(.045,.55,VERTEX.y);
 // All load-bearing bark and stems stay at the exact native collision pose.
 VERTEX.xz+=regional_breeze(MODEL_MATRIX,TIME,leaf*anchor,.036);
}
void fragment(){
 vec3 pigment=OUTPUT_IS_SRGB?COLOR.rgb:pow(max(COLOR.rgb,vec3(.0001)),vec3(2.2));
 bool photo=UV2.x>.5 && UV2.x<1.5 && UV2.y>=1.99;
 vec2 card_uv=vec2((fract(UV.x*4.)+clamp(floor(UV2.y-1.99),0.,1.))*.5,UV.y);
 vec4 atlas=photo?texture(orchard_photo_sprays,card_uv):texture(leaf_atlas,UV);
 ALPHA=atlas.a;
 ALPHA_SCISSOR_THRESHOLD=.27;
 ALPHA_ANTIALIASING_EDGE=.17;
 ALPHA_TEXTURE_COORDINATE=photo?card_uv*vec2(textureSize(orchard_photo_sprays,0)):UV*vec2(textureSize(leaf_atlas,0));
 // Use original authored atlas/alpha, species geometry/normals and per-tree tint.
 vec3 dx=dFdx(VERTEX),dy=dFdy(VERTEX);
 vec2 bark_m=vec2(-UV2.x-.01,UV2.y);
 vec2 bark_dx=dFdx(bark_m),bark_dy=dFdy(bark_m);
 float bark_coverage=1.-smoothstep(.012,.080,max(length(bark_dx),length(bark_dy)));
 float luminance=dot(atlas.rgb,vec3(.2126,.7152,.0722));
 float leaf_px=max(length(dFdx(UV)),length(dFdy(UV)));
 float leaf_detail=1.-smoothstep(.0010,.0065,leaf_px);
 // Limited apparent vein slope. Cutout boundaries must not create dark rims.
 float leaf_height=luminance*.0014;
 float ldx=dFdx(leaf_height),ldy=dFdy(leaf_height);
 if(UV2.x<0.){
  vec3 bark_tex=texture(bark_photo_strip,bark_m*vec2(1.42,.71)).rgb;
  vec3 bark_color=mix(bark_tex,pigment*atlas.rgb,.15);
  ALBEDO=bark_color;
  ROUGHNESS=.952;SPECULAR=.16;
  if(bark_coverage>.002){
  // Physically scaled, hand-authored bark fissures: procedural, not represented
  // as a photograph. Ridges follow the individual actual branch cylinder.
  // Evaluate fissures only on timber, with the smoothstep derivative
  // computed analytically before applying footprint gradients. Do not
  // burden the much larger leaf-card screen area with bark trigonometry.
  float bend=.28*sin(bark_m.y*6.5)+.15*sin(bark_m.y*17.7);
  float rp=bark_m.x*96.+bend+bark_m.y*.7;
  float pp=bark_m.x*31.6+bark_m.y*.47+sin(bark_m.y*2.1)*.55;
  float plate=sin(pp);
  float r=clamp((sin(rp)-.31)/.61,0.,1.);
  float q=clamp((plate+.5)/1.3,0.,1.);
  float rshape=r*r*(3.-2.*r),pshape=q*q*(3.-2.*q);
  float fissure=rshape*(.65+.35*pshape);
  vec2 rgrad=cos(rp)*vec2(96.,.28*6.5*cos(bark_m.y*6.5)+.15*17.7*cos(bark_m.y*17.7)+.7);
  vec2 pgrad=cos(pp)*vec2(31.6,.47+1.155*cos(bark_m.y*2.1));
  vec2 fissure_grad=rgrad*(6.*r*(1.-r)/.61)*(.65+.35*pshape)+pgrad*(6.*q*(1.-q)/1.3)*rshape*.35;
  vec2 height_grad=-.0032*fissure_grad+.0008*pgrad;
  ALBEDO=bark_color*(1.+(.085*plate-.15*fissure)*bark_coverage);
  NORMAL=walkway_relief_normal(NORMAL,dx,dy,dot(height_grad,bark_dx),dot(height_grad,bark_dy),bark_coverage);
  ROUGHNESS=clamp(.952+.036*fissure*bark_coverage-.034*plate*bark_coverage,.86,.995);
  }
 }else if(UV2.x<1.5){
  ALBEDO=photo?atlas.rgb*clamp(.82+dot(pigment,vec3(.2126,.7152,.0722))*.45,.82,1.10):pigment*atlas.rgb;
  // Keep natural backlighting below actual sunlit leaf colour, never emission.
  NORMAL=walkway_relief_normal(NORMAL,dx,dy,ldx,ldy,leaf_detail*smoothstep(.35,.75,atlas.a)*.45);
  ROUGHNESS=photo?clamp(.83-.045*luminance*leaf_detail,.76,.9):clamp(.91-.072*luminance*leaf_detail,.83,.97);
  SPECULAR=.18+.04*leaf_detail*luminance;
  BACKLIGHT=ALBEDO*.085;
 }else{
  ALBEDO=pigment*atlas.rgb;
  ROUGHNESS=UV2.x>3.5?.89:.95;
  SPECULAR=.16;
  BACKLIGHT=ALBEDO*.045;
 }
}
