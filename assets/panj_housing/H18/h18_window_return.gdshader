shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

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
	ALBEDO = wall * (vec3(1.0) + returns*vec3(0.31,0.39,0.50));
	ROUGHNESS = 0.9;
}
