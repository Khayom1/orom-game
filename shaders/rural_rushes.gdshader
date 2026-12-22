shader_type spatial;
render_mode world_vertex_coords, cull_disabled, diffuse_burley;
// Original opaque curved geometry. No alpha cards, textures or physics bodies.
uniform vec3 viewer_position=vec3(0.0,-1000.0,0.0);
uniform float wind_strength:hint_range(0.0,1.0)=0.2;
uniform float wetness:hint_range(0.0,1.0)=0.0;
varying float seed_head;
varying float height_mix;
varying float variation;
void vertex(){
 seed_head=COLOR.g;
 height_mix=UV.y;
 variation=INSTANCE_CUSTOM.r;
 float flex=COLOR.r;
 vec3 anchor=MODEL_MATRIX[3].xyz;
 float fade=1.0-smoothstep(62.0,83.0,distance(anchor.xz,viewer_position.xz));
 VERTEX=anchor+(VERTEX-anchor)*fade;
 float wave=sin(anchor.x*0.63+anchor.z*0.39+TIME*1.55+INSTANCE_CUSTOM.a*6.28);
 VERTEX.xz+=vec2(0.045,0.027)*wave*flex*wind_strength;
 float touch=(1.0-smoothstep(0.13,0.58,distance(anchor.xz,viewer_position.xz)))*(1.0-smoothstep(1.0,2.0,abs(anchor.y-viewer_position.y)));
 vec2 away=normalize(anchor.xz-viewer_position.xz+vec2(0.0001,0.0002));
 VERTEX.xz+=away*touch*flex*0.18;
 VERTEX.y-=touch*flex*0.08;
}
void fragment(){
 if(!FRONT_FACING){NORMAL=-NORMAL;}
 vec3 green=mix(vec3(0.09,0.17,0.045),vec3(0.28,0.35,0.09),height_mix*0.6+variation*0.32);
 vec3 color=mix(green,vec3(0.30,0.24,0.12),smoothstep(0.72,0.98,seed_head));
 ALBEDO=color*mix(1.0,0.76,wetness);
 ROUGHNESS=mix(0.88,0.69,wetness);
 SPECULAR=0.16;
 BACKLIGHT=color*0.14;
 AO=mix(0.68,1.0,height_mix);
}
