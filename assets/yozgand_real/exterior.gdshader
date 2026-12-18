shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// UV in metres. UV2.x is surface family; no external textures nor private imagery.
float randpt(vec2 p){
	vec3 p3=fract(vec3(p.xyx)*.1031);
	p3+=dot(p3,p3.yzx+33.33);
	return fract((p3.x+p3.y)*p3.z);
}
float grain(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(randpt(i),randpt(i+vec2(1,0)),f.x),
		mix(randpt(i+vec2(0,1)),randpt(i+vec2(1)),f.x),f.y);
}
void fragment() {
	vec3 c=COLOR.rgb;
	float v=1.0;
	float tag=UV2.x;
	float distf=clamp(1.0-length(fwidth(UV))*.9,0.,1.);
	ROUGHNESS=.88;
	if ((tag>.5 && tag<1.5) || tag>6.5) {
		// Rolled galvanized sheets with narrow standing folds and lapped field joints.
		float a=UV.x*4.7, fw=max(fwidth(a),.003);
		float fold=(1.-smoothstep(.04,.10+fw,abs(fract(a)-.5)))*(1.-smoothstep(.14,.6,fw));
		float joint=1.-smoothstep(.005,.025+fwidth(UV.y),abs(fract(UV.y/2.45)-.50));
		v=.98+.15*fold-.10*joint*distf+.025*(grain(UV*.75)-.5);
		ROUGHNESS=tag>6.5?.54:.87; METALLIC=tag>6.5?.22:0.;
	} else if (tag>1.5 && tag<2.5) {
		// Uneven lime wash, little splash staining toward the foot of the wall.
		v=.96+.07*grain(UV*1.8)-.11*(1.-smoothstep(0.,.65,UV.y))*grain(UV*3.);
	} else if (tag>2.5 && tag<3.5) {
		vec2 m=UV*vec2(1.8,3.5); m.x+=.5*mod(floor(m.y),2.);
		vec2 j=abs(fract(m)-.5);
		v=.95+.09*grain(floor(m))-.18*smoothstep(.45,.50,max(j.x,j.y))*distf;
	} else if (tag>3.5 && tag<4.5) {
		v=.91+.13*grain(vec2(UV.x*18.,UV.y*.32))-.12*(1.-smoothstep(.008,.035+fwidth(UV.x),abs(fract(UV.x*5.)-.5)))*distf;
	} else if (tag>4.5 && tag<5.5) {
		ROUGHNESS=.28; METALLIC=.32; v=1.+.25*sin(UV.y*1.3+UV.x*.4);
	}
	c*=v;
	if (!OUTPUT_IS_SRGB) {c=mix(c/12.92,pow(max((c+.055)/1.055,vec3(0.)),vec3(2.4)),step(vec3(.04045),c));}
	ALBEDO=c;
}
