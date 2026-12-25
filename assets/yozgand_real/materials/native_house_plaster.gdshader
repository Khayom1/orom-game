shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
#include "res://assets/yozgand_real/materials/normal_frame.gdshaderinc"

uniform sampler2D authored_paint : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D relief : filter_linear_mipmap_anisotropic,repeat_enable;
uniform vec4 authored_color : source_color=vec4(1.);
uniform float authored_roughness=.90;
uniform float authored_specular=.35;
uniform bool use_vertex_pigment=true;
uniform bool exterior_foot=false;
uniform bool architecture_filter_v2=true;
uniform vec4 foot_planes;
uniform float foot_height=0.;
varying vec3 world_p;
varying vec3 object_p;
varying vec3 object_n;

void vertex(){
	world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	object_p=VERTEX;
	object_n=NORMAL;
}
void fragment(){
	vec3 n_world=mat3(INV_VIEW_MATRIX)*NORMAL;
	vec2 uv_detail=vec2(abs(n_world.x)>.707 ? world_p.z:world_p.x, world_p.y)/1.38;
	if(architecture_filter_v2 && abs(n_world.y)<.35){
		vec2 tangent=normalize(vec2(n_world.z,-n_world.x)+vec2(1e-10));
		uv_detail=vec2(dot(world_p.xz,tangent),world_p.y)/1.38;
	}
	vec4 sample_a=texture(relief,uv_detail);
	vec4 sample_b=texture(relief,uv_detail+vec2(.43,.68));
	float mingle=.50+.37*sin(world_p.x*.70+world_p.z*.51+world_p.y*.40);
	vec4 micro=mix(sample_a,sample_b,mingle);
	float detail=1.-smoothstep(.021,.168,length(fwidth(uv_detail)));
	ALBEDO=authored_color.rgb*(use_vertex_pigment?COLOR.rgb:vec3(1.))*texture(authored_paint,UV).rgb*(1.+(micro.r-.50)*.40*detail);
	vec2 coat_slope=(micro.gb*2.-1.)*detail*.55;
	if(!architecture_filter_v2)NORMAL=layered_normal(VERTEX,NORMAL,uv_detail,micro.gb*2.-1.,detail*.55);
	AO=mix(1.,max(micro.a,.64),detail*.46);
	AO_LIGHT_AFFECT=.16;
	if(exterior_foot){
		// Both conditions are required: outward axis of an actual outer
		// plaster plane, and the low exterior foot. Inner wall returns,
		// surface normals facing back toward rooms and upper walls keep
		// their exact authored material. No projected overlay or extra read.
		vec2 outside=mix(foot_planes.xz,foot_planes.yw,step(vec2(0.),object_n.xz));
		vec2 d=abs(object_p.xz-outside);
		vec2 sided=(1.-smoothstep(vec2(.035),vec2(.104),d))*smoothstep(vec2(.78),vec2(.97),abs(object_n.xz));
		float face = max(sided.x,sided.y)*(1.-smoothstep(.12,.32,abs(object_n.y)));
		float h=object_p.y-foot_height;
		float foot=(1.-smoothstep(.12,.76,h+micro.r*.087))*face*(.84+.16*detail);
		// Thin dust/capillary shading on mineral paint, rather than an
		// emitted amber stripe. At night the same surface remains diffuse.
		// Local washed base and worn lime details on the actual exterior
		// wall only: no interior, window/door or emission edits.
		float band_top=.56+.11*(micro.r-.5);
		float rim=face*(1.-smoothstep(.014,.035+fwidth(object_p.y),abs(h-band_top)));
		float weather=foot*smoothstep(.43,.70,micro.b);
		float stain=foot*smoothstep(.51,.75,sample_a.a*sample_b.g+.18);
		ALBEDO *= 1.-foot*(.11+.086*micro.b)-.038*stain+.022*rim;
		AO *= 1.-.136*foot-.055*weather;
	}
	vec2 fine_uv=uv_detail*4.3;
	float fine_gate=1.-smoothstep(.035,.23,length(fwidth(fine_uv)));
	vec4 fine=texture(relief,fine_uv);
	ALBEDO*=1.+(fine.r-.50)*fine_gate*.092;
	if(architecture_filter_v2){
		coat_slope+=(fine.gb*2.-1.)*fine_gate*.23;
		NORMAL=layered_normal(VERTEX,NORMAL,uv_detail,coat_slope,1.);
	}else NORMAL=layered_normal(VERTEX,NORMAL,fine_uv,fine.gb*2.-1.,fine_gate*.23);
	AO*=mix(1.,max(fine.a,.72),fine_gate*.16);
	ROUGHNESS=clamp(authored_roughness+(micro.r-.50)*detail*.07,0.,1.);
	SPECULAR=authored_specular;
}
