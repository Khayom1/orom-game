shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://assets/yozgand_real/materials/normal_frame.gdshaderinc"

uniform sampler2D real_plaster_relief : hint_default_white,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D original_plaster : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 point_local;
varying vec3 face_local;
varying vec3 tint;

void vertex() {
	point_local = VERTEX;
	face_local = NORMAL;
	tint = COLOR.rgb;
}

float aperture_return(vec2 surface_point, vec2 opening, vec2 stretch) {
	vec2 d = (surface_point - opening) * stretch;
	return 1.0 - smoothstep(0.04,1.0,dot(d,d));
}

void fragment() {
	vec3 p = point_local;
	vec3 n = face_local;
	vec3 wall = texture(original_plaster,UV).rgb * tint;
	// Seen only on the inside faces of the two photographed room apertures.
	// Existing scene lights still supply ALL light; this is a surface tone for
	// a soft window-side return, not emissive glass, injected lights or GI.
	float front = step(0.92,n.z) * (1.0 - step(0.028,abs(p.z+6.385)));
	float left = step(0.92,n.x) * (1.0 - step(0.028,abs(p.x+6.735)));
	float right = step(0.92,-n.x) * (1.0 - step(0.028,abs(p.x-6.735)));
	float guest = step(0.05,p.y) * (1.0 - step(3.13,p.y));
	float stairs = step(3.27,p.y);
	float a = front * guest * max(
		aperture_return(p.xy,vec2(-4.65,1.40),vec2(0.53,0.62)),
		aperture_return(p.xy,vec2(-2.35,1.32),vec2(0.76,0.66)));
	float b = left * guest * (1.0 - step(-1.22,p.z))
		* aperture_return(p.zy,vec2(-3.20,1.35),vec2(0.45,0.60));
	float c = stairs * front * aperture_return(p.xy,vec2(5.38,4.62),vec2(0.68,0.58));
	float d = stairs * right * aperture_return(p.zy,vec2(-3.20,4.58),vec2(0.51,0.60));
	float returns = max(max(a,b),max(c,d));
	vec2 metre_uv=vec2(abs(n.x)>.707?p.z:p.x,p.y)/1.38;
	vec4 coat=texture(real_plaster_relief,metre_uv);
	float reveal=1.-smoothstep(.018,.165,length(fwidth(metre_uv)));
	float height_in_storey=mod(max(p.y,0.),3.2);
	// Subtle lower plaster wear at real walls. Window-side light tone is still
	// the existing shader, with no emissive or time-of-day workaround.
	float dust=(1.-smoothstep(.11,.54,height_in_storey))*.10;
	wall*=1.+((coat.r-.5)*.55-dust)*reveal;
	NORMAL=layered_normal(VERTEX,NORMAL,metre_uv,coat.gb*2.-1.,reveal*.62);
	AO=mix(1.,max(.63,coat.a),reveal*.55);
	AO_LIGHT_AFFECT=.16;
	ALBEDO = wall * (vec3(1.0) + returns*vec3(0.31,0.39,0.50));
	ROUGHNESS = 0.9;
	// Exterior lower wall only. Opposite normals preserve each inside window
	// return; the explicit physical facade plane excludes reveals and yard.
	float exterior_face = smoothstep(.81,.94,-normalize(n).z);
	float actual_front = 1.-smoothstep(.008,.035,abs(p.z+6.615));
	if (exterior_face*actual_front>.001 && p.y>=-.04 && p.y<.72) {
		float deposition=.049*sin(p.x*1.19)+.027*sin(p.x*2.71+.78);
		float old_lime=1.-smoothstep(.14,.56,p.y+deposition);
		float capillary=exterior_face*actual_front*old_lime*smoothstep(-.035,.035,p.y);
		float mineral=capillary*(.92+.10*(coat.r-.50)*reveal);
		ALBEDO*=mix(vec3(1.),vec3(.79,.76,.70),mineral);
		ROUGHNESS=mix(ROUGHNESS,.97,.62*mineral);
		SPECULAR=.5*(1.-.22*mineral);
	}
}
