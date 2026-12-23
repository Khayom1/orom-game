// A second physical-lithology layer, not a fourth arbitrary noise texture.
// Shared with the road shader: Poly Haven Gravel Ground 01, 2048x2048.
// R measured luminance, GB signed GL normal xy, A measured roughness.
uniform sampler2D soil_gravel_scan : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool soil_gravel_ready=false;
vec2 mineral_layer_uv(vec2 metres,float bed,float macro){
 return vec2(.786*metres.x+.618*metres.y,-.618*metres.x+.786*metres.y)/3.0+vec2(bed,macro)*.135;
}
float mineral_layer_coverage(vec2 dx,vec2 dy){
 return 1.-smoothstep(.058,.30,max(length(dx),length(dy)));
}
vec3 mineral_layer_normal(vec3 n,vec3 dx,vec3 dy,vec2 ux,vec2 uy,vec2 normal_xy,float exposure){
 vec3 tx=cross(dy,n),ty=cross(n,dx);
 vec3 tangent=tx*ux.x+ty*uy.x;
 vec3 bitangent=tx*ux.y+ty*uy.y;
 float scale=inversesqrt(max(max(dot(tangent,tangent),dot(bitangent,bitangent)),1e-12));
 vec2 s=(normal_xy*2.-1.)*exposure*.62;
 return normalize(n+(tangent*s.x+bitangent*s.y)*scale);
}
vec3 mineral_layer_colour(vec3 soil,vec4 study,float weight){
 // Colour still belongs to the pre-existing local soil palette. The scan
 // contributes actual fine facets and shallow cavities rather than flat grey.
 float fragment_tone=clamp((study.r-.5)*.78,-.31,.31);
 return soil*(1.+fragment_tone*weight);
}
float mineral_layer_roughness(float previous,vec4 study,float weight){
 return mix(previous,clamp(study.a,.82,.995),weight*.72);
}
