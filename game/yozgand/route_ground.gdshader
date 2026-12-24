shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://game/yozgand/panj_surface_detail.gdshaderinc"
#include "res://game/yozgand/settlement_cover.gdshaderinc"
#include "res://game/yozgand/soil_gravel_finish.gdshaderinc"
// Real CC0 sparse pasture scan (Poly Haven, Amal Kumar, 2 m tile).
// The vegetation material replaces one of the two near-earth study reads;
// no added mesh, decal or additional texture fetch on close pixels.
uniform sampler2D sparse_grass_study : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool sparse_grass_ready=false;
uniform sampler2D aggregate_tile : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
// Same already shipped regional matte color map and projection as VisualValley.
uniform sampler2D regional_palette : source_color, filter_linear_mipmap, repeat_disable;
float hash1(vec2 p){return fract(sin(dot(mod(p,1024.),vec2(37.13,17.29)))*43758.54);}
vec3 work_color(vec3 c){return OUTPUT_IS_SRGB ? c : pow(max(c,vec3(.001)),vec3(2.2));}
void fragment(){
 vec2 p=UV;
 vec2 pixel_metres=fwidth(p);
 // At the streamed tile horizon, carry the very same low-frequency valley
 // shade rather than a hard square cut. Playable foreground, farm rows, other
 // land coverage, and the Panj district outside the outer ring remain original.
 float region_border=max(abs(p.x),abs(p.y));
 float valid_palette=smoothstep(1400.,1530.,region_border)*
   (1.-smoothstep(4410.,4640.,region_border));
 float footprint=length(pixel_metres);
 // Original relief reaches exactly zero at a .47m pixel footprint.
 // Start the shared palette only after that, including unusually high-res
 // cameras; magnified, previously resolved detail can never be switched off.
 float handoff=valid_palette*smoothstep(390.,558.,distance(CAMERA_POSITION_WORLD.xz,p))*
   smoothstep(.47,.61,footprint);
 vec2 region_uv=p/9660.+.5;
 vec2 d_uv_x=dFdx(region_uv),d_uv_y=dFdy(region_uv);
 vec2 map_dx=dFdx(p),map_dy=dFdy(p);
 float rock_coverage=mineral_layer_coverage(map_dx,map_dy);
 vec3 regional=vec3(0.);
 if(handoff>.0001){
  vec3 c=textureGrad(regional_palette,region_uv,d_uv_x,d_uv_y).rgb;
  vec3 rgb=OUTPUT_IS_SRGB ? c : pow(max(c,vec3(0.)),vec3(1./2.2));
  regional=mix(vec3(.503,.456,.356),clamp(rgb,vec3(.25,.30,.18),vec3(.69,.65,.49)),.77);
 }
 if(handoff>=1.){
  // The distant palette already fully replaced all field detail. This band
  // (1530..4410m) is outside both settlement masks and has no mineral relief.
  ALBEDO=work_color(clamp(regional,vec3(.1),vec3(.8)));ROUGHNESS=.99;SPECULAR=.12*rock_coverage;
 }else{
 // Original reusable ground material data; three filtered scales across broad
 // game-authored field strips. This is not cadastral landuse/ownership imagery.
 vec3 detail=texture(aggregate_tile,p*.48).rgb;
 vec2 rotated=vec2(.91*p.x-.415*p.y,.415*p.x+.91*p.y);
 vec3 mid=texture(aggregate_tile,rotated*.036+vec2(.14,.48)).rgb;
 vec3 broad=texture(aggregate_tile,p*.0032+vec2(.35,.12)).rgb;
 float low=broad.g-.5, midtone=mid.g-.5;
 vec2 a=vec2(.945*p.x+.327*p.y,-.327*p.x+.945*p.y);
 float band=floor((a.x+low*5.)/82.);
 float offset=hash1(vec2(band,7.))*96.;
 vec2 uvfield=vec2((a.x+low*5.)/82.,(a.y+offset+low*12.)/132.);
 vec2 cell=floor(uvfield);float rowid=hash1(cell);
 vec3 loam=vec3(.47,.413,.304), grass=vec3(.409,.444,.294);
 vec3 pale=vec3(.591,.539,.385), crop=vec3(.476,.495,.326);
 vec3 field=mix(loam,pale,smoothstep(.12,.36,rowid));
 field=mix(field,crop,smoothstep(.37,.67,rowid));
 field=mix(field,grass,smoothstep(.70,.92,rowid));
 // No high-contrast striping at grazing angles; row direction and spacing vary
 // from plot to plot. Fine furrows resolve only within the near field.
 float theta=(rowid-.5)*.71;
 float across=a.x*cos(theta)+a.y*sin(theta);
 float px=max(pixel_metres.x,pixel_metres.y);
 float row=.5+.5*cos(6.283*(across/(.68+.48*rowid)+midtone*.17));
 float ridge=(row-.5)*.049*(1.-smoothstep(.12,.49,px));
 vec2 field_edge=min(fract(uvfield),1.-fract(uvfield))*vec2(82.,132.);
 float bund=(1.-smoothstep(.4,1.25,min(field_edge.x,field_edge.y)))*(1.-smoothstep(.8,4.,px));
 field=mix(field,vec3(.50,.468,.327),bund*.78);
 field+=vec3(1.,.93,.79)*(.10*(detail.r-.5)+.20*midtone+.25*low+ridge);
 float relief=(1.-smoothstep(.075,.47,footprint))*.57;
 vec2 rock_uv=mineral_layer_uv(p,mid.g,broad.g);
 vec2 rock_dx=dFdx(rock_uv),rock_dy=dFdy(rock_uv);
 vec3 geom_dx=dFdx(VERTEX),geom_dy=dFdy(VERTEX);
 // Ploughed dirt and earthen bunds may expose pebbles. Green cultivated
 // plots retain their existing continuous vegetation and row markings.
 float soil_exposure=(1.-smoothstep(.35,.65,rowid))*
      smoothstep(.38,.78,.62*mid.g+.38*broad.g);
 float rock_weight=rock_coverage*max(soil_exposure,bund*.34);
 float soil_rough=.99;
 if(handoff>.0001){
  field=mix(field,regional,handoff);
 }else{
  if(relief>0.){
  vec4 photo;
  if(sparse_grass_ready){
   // Respect the existing plot classification and physically scaled
   // derivatives. Preserve the old two-read soil outside vegetated cells.
   float grass_fraction=smoothstep(.37,.78,rowid)*(1.-bund*.9);
   if(grass_fraction>.015){
    vec2 guv=p*.5+vec2(.17,.38);
    // Substitutes one of the two old normal/color reads. Reusing the
    // second soil tile retains non-periodic broad-scale field variation.
    vec4 base_study=textureGrad(actual_aggregate,p*.56,map_dx*.56,map_dy*.56);
    vec4 grass_study=textureGrad(sparse_grass_study,guv,map_dx*.5,map_dy*.5);
    photo=mix(base_study,grass_study,grass_fraction);
    // True patch-level roots, scattered blades and exposed earth.
    // The masked tint preserves local land palette and vanishes before
    // the scan footprint becomes sub-pixel. Tracks and slabs are applied later.
    float plant=grass_study.a;
    float texture_tone=(grass_study.r-.5)*.28;
    vec3 ground_tint=vec3(.035,.006,-.019)+vec3(-.15,.16,-.09)*(plant-.128);
    field+=grass_fraction*relief*(vec3(1.,.95,.82)*texture_tone+ground_tint);
   }else{photo=panj_detail_sample(p);}
  }else{photo=panj_detail_sample(p);}
  field+=vec3(1.,.94,.81)*(photo.r-.5)*relief*.37;
  NORMAL=layered_normal(VERTEX,NORMAL,p,photo.gb*2.-1.,relief);
  }else{NORMAL=normalize(NORMAL);}
  if(soil_gravel_ready && rock_weight>.003){
   vec4 rock=textureGrad(soil_gravel_scan,rock_uv,rock_dx,rock_dy);
   field=mineral_layer_colour(field,rock,rock_weight);
   NORMAL=mineral_layer_normal(NORMAL,geom_dx,geom_dy,rock_dx,rock_dy,rock.gb,rock_weight);
   soil_rough=mineral_layer_roughness(soil_rough,rock,rock_weight);
  }
 }
 field=settlement_soil(p,field,detail.r,broad.g,px);
 field=frontage_finish(p,field,detail.r,mid.g,map_dx,map_dy);
 ALBEDO=work_color(clamp(field,vec3(.1),vec3(.8)));ROUGHNESS=soil_rough;SPECULAR=.12*rock_coverage;
 }
}
