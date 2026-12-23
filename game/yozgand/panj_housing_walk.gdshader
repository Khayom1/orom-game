shader_type spatial;
#include "res://assets/yozgand_real/materials/normal_frame.gdshaderinc"
#include "res://game/yozgand/walkway_relief.gdshaderinc"
uniform sampler2D mineral:hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
void fragment(){
 // Existing UV is .52 repeats/metre. Preserve the original .62x.43m
 // alternating slab dimensions and original physical mesh.
 vec2 p=UV/.52;
 float footprint=max(length(dFdx(p)),length(dFdy(p)));
 float visible_detail=1.-smoothstep(.015,.10,footprint);
 vec2 tile=p/vec2(.62,.43);
 tile.x+=.5*mod(floor(tile.y),2.);
 vec2 edge=min(fract(tile),1.-fract(tile))*vec2(.62,.43);
 float seam=min(edge.x,edge.y);
 vec2 stone_uv=UV*1.31;
 vec4 stone=texture(mineral,stone_uv);
 float grain=stone.r;
 float chip=(grain-.5)*.003;
 float grout=(1.-smoothstep(.003,.012+footprint*.32,seam+chip))*visible_detail;
 float bevel=(1.-smoothstep(.008,.023+footprint*.30,seam+chip))*visible_detail;
 float id=walkway_id(floor(tile));
 // Keep the prior walk's middle-tone palette. Grain, weathered individual
 // flags, chipped rims and slightly dusty mortar add local contrast only.
 vec3 face=mix(vec3(.38,.342,.288),vec3(.486,.451,.385),grain);
 face*=1.+(id-.50)*.082*visible_detail;
 face-=vec3(grout*.049+bevel*.014);
 float virtual_height=.0055*smoothstep(.004,.019,seam+chip)+.0016*(grain-.5);
 vec3 dx=dFdx(VERTEX),dy=dFdy(VERTEX);
 NORMAL=walkway_relief_normal(NORMAL,dx,dy,dFdx(virtual_height),dFdy(virtual_height),visible_detail);
 NORMAL=layered_normal(VERTEX,NORMAL,stone_uv,stone.gb*2.-1.,.38*visible_detail);
 ALBEDO=max(face,vec3(.03));
 ROUGHNESS=clamp(.905+.035*(1.-grain)+.035*grout-.021*(id-.5)*visible_detail,.82,.98);
 SPECULAR=.17;
}
