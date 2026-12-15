shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/shore.gdshaderinc"
uniform float clock_seconds=0.0;
uniform float breeze=0.6;
uniform sampler2D bed_albedo:source_color,filter_linear_mipmap,repeat_enable;
uniform vec4 impulse_0=vec4(0,0,100,0);
uniform vec4 impulse_1=vec4(0,0,100,0);
uniform vec4 impulse_2=vec4(0,0,100,0);
uniform vec4 impulse_3=vec4(0,0,100,0);
uniform vec4 impulse_4=vec4(0,0,100,0);
uniform vec4 impulse_5=vec4(0,0,100,0);
varying vec2 world_xz;
#include "res://shaders/lake_motion.gdshaderinc"
void vertex() {
 world_xz=(MODEL_MATRIX*vec4(VERTEX,1.0)).xz;
 VERTEX.y+=(swell(world_xz,clock_seconds)+swash(world_xz,clock_seconds,breeze))*(1.0-smoothstep(5.0,11.0,world_xz.y));
}
float ring(vec4 impulse) {
 float radius=impulse.z*1.45;
 float d=distance(world_xz,impulse.xy);
 return sin((d-radius)*16.0)*exp(-abs(d-radius)*5.0)*exp(-impulse.z*.9)*impulse.w;
}
void fragment() {
 float impact=ring(impulse_0)+ring(impulse_1)+ring(impulse_2)+ring(impulse_3)+ring(impulse_4)+ring(impulse_5);
 float wave=sin(UV.x*8.0+UV.y*4.0-clock_seconds*3.4)*.035+sin(UV.y*12.0-clock_seconds*5.0)*.018;
 vec3 bed=texture(bed_albedo,world_xz*.65).rgb*vec3(.38,.47,.41);
 ALBEDO=mix(mix(vec3(.075,.17,.16),vec3(.19,.27,.21),smoothstep(-.015,.04,wave)),bed,.28)+vec3(.12,.15,.12)*abs(impact);
 NORMAL_MAP=normalize(vec3(wave+impact*.13,.02*cos(UV.y*13.0-clock_seconds*4.0)+impact*.08,1.0))*.5+.5;
 ROUGHNESS=.4;SPECULAR=.28;METALLIC=0.0;
}
