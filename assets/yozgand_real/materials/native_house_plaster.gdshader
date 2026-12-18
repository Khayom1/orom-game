shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
#include "res://assets/yozgand_real/materials/normal_frame.gdshaderinc"

uniform sampler2D authored_paint : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D relief : filter_linear_mipmap_anisotropic,repeat_enable;
uniform vec4 authored_color : source_color=vec4(1.);
uniform float authored_roughness=.90;
uniform float authored_specular=.35;
uniform bool use_vertex_pigment=true;
varying vec3 world_p;

void vertex(){world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
	vec3 n_world=mat3(INV_VIEW_MATRIX)*NORMAL;
	vec2 uv_detail=vec2(abs(n_world.x)>.707 ? world_p.z:world_p.x, world_p.y)/1.38;
	vec4 sample_a=texture(relief,uv_detail);
	vec4 sample_b=texture(relief,uv_detail+vec2(.43,.68));
	float mingle=.50+.37*sin(world_p.x*.70+world_p.z*.51+world_p.y*.40);
	vec4 micro=mix(sample_a,sample_b,mingle);
	float detail=1.-smoothstep(.021,.168,length(fwidth(uv_detail)));
	ALBEDO=authored_color.rgb*(use_vertex_pigment?COLOR.rgb:vec3(1.))*texture(authored_paint,UV).rgb*(1.+(micro.r-.50)*.40*detail);
	NORMAL=layered_normal(VERTEX,NORMAL,uv_detail,micro.gb*2.-1.,detail*.55);
	AO=mix(1.,max(micro.a,.64),detail*.46);
	AO_LIGHT_AFFECT=.16;
	ROUGHNESS=authored_roughness;
	SPECULAR=authored_specular;
}
