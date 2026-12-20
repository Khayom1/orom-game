shader_type spatial;
// Offline-baked, 2.70 m pedestrian walk. This texture stores unrelated data
// in RGB: read scalar grain only, never display those channels as albedo.
uniform sampler2D mineral: hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
void fragment(){
 vec2 p=UV/.52;
 float detail=1.-smoothstep(.015,.10,max(length(dFdx(p)),length(dFdy(p))));
 vec2 tile=p/vec2(.62,.43);
 tile.x+=.5*mod(floor(tile.y),2.);
 vec2 edge=min(fract(tile),1.-fract(tile))*vec2(.62,.43);
 float joint=(1.-smoothstep(.003,.012,min(edge.x,edge.y)))*detail;
 float grain=texture(mineral,UV*1.31).r;
 ALBEDO=mix(vec3(.38,.342,.288),vec3(.486,.451,.385),grain)-vec3(joint*.049);
 ROUGHNESS=.91;
}
