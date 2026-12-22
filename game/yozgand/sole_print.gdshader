shader_type spatial;
render_mode cull_disabled, shadows_disabled, specular_disabled;
varying vec4 mark;
void vertex(){ mark=INSTANCE_CUSTOM; }
void fragment(){
	vec2 p=(UV-vec2(0.5))*2.0;
	p.x *= mark.b>0.5 ? -1.0 : 1.0;
	float toe=length(vec2((p.x+0.055+p.y*0.16)/0.80,(p.y+0.38)/0.59));
	float heel=length(vec2((p.x-0.09)/0.65,(p.y-0.53)/0.39));
	float edge=1.0-smoothstep(0.85,1.0,min(toe,heel));
	float tread=0.70+0.30*smoothstep(-0.2,0.5,cos(26.0*p.y-4.0*abs(p.x)));
	ALBEDO=mix(vec3(0.155,0.106,0.066),vec3(0.078,0.055,0.036),mark.g);
	ROUGHNESS=0.96; ALPHA=edge*tread*mark.r;
}
