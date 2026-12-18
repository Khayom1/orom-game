shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
#include "res://game/yozgand/panj_surface_detail.gdshaderinc"
uniform sampler2D aggregate_tile : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
float hash1(vec2 p){return fract(sin(dot(mod(p,1024.),vec2(37.13,17.29)))*43758.54);}
vec3 work_color(vec3 c){return OUTPUT_IS_SRGB ? c : pow(max(c,vec3(.001)),vec3(2.2));}
void fragment(){
 vec2 p=UV;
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
 float px=max(fwidth(p.x),fwidth(p.y));
 float row=.5+.5*cos(6.283*(across/(.68+.48*rowid)+midtone*.17));
 float ridge=(row-.5)*.049*(1.-smoothstep(.12,.49,px));
 vec2 field_edge=min(fract(uvfield),1.-fract(uvfield))*vec2(82.,132.);
 float bund=(1.-smoothstep(.4,1.25,min(field_edge.x,field_edge.y)))*(1.-smoothstep(.8,4.,px));
 field=mix(field,vec3(.50,.468,.327),bund*.78);
 field+=vec3(1.,.93,.79)*(.10*(detail.r-.5)+.20*midtone+.25*low+ridge);
 vec4 photo=panj_detail_sample(p);
 float relief=panj_detail_coverage(p)*.57;
 field+=vec3(1.,.94,.81)*(photo.r-.5)*relief*.37;
 NORMAL=layered_normal(VERTEX,NORMAL,p,photo.gb*2.-1.,relief);
 ALBEDO=work_color(clamp(field,vec3(.1),vec3(.8)));ROUGHNESS=.99;
}
