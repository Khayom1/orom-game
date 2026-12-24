shader_type spatial;
render_mode unshaded, cull_back, fog_disabled;
uniform sampler2D face : source_color, filter_linear_mipmap, repeat_disable;
uniform float kph = 0.0;
uniform float rpm = 0.0;
uniform int gear = 0;
uniform bool ignition = false;
uniform int lamps = 0;
uniform bool braking = false;

// Local signed distances keep the numerals sharp without refreshing a texture or viewport.
float line_sdf(vec2 p, vec2 a, vec2 b) {
	vec2 v=b-a; return length(p-a-v*clamp(dot(p-a,v)/dot(v,v),0.0,1.0));
}
float stroke(vec2 p, vec2 a, vec2 b) {
	float w=max(fwidth(p.x),fwidth(p.y));
	return 1.0-smoothstep(0.076-w*.35,0.076+w*.75,line_sdf(p,a,b));
}
float digit(vec2 p,int n) {
	if(n<0 || n>9)return 0.;
	int masks[10] = int[10](63,6,91,79,102,109,125,7,127,111);
	int m=masks[n]; float c=0.;
	if((m&1)!=0)c=max(c,stroke(p,vec2(.16,.08),vec2(.84,.08)));
	if((m&2)!=0)c=max(c,stroke(p,vec2(.92,.18),vec2(.92,.89)));
	if((m&4)!=0)c=max(c,stroke(p,vec2(.92,1.11),vec2(.92,1.82)));
	if((m&8)!=0)c=max(c,stroke(p,vec2(.16,1.92),vec2(.84,1.92)));
	if((m&16)!=0)c=max(c,stroke(p,vec2(.08,1.11),vec2(.08,1.82)));
	if((m&32)!=0)c=max(c,stroke(p,vec2(.08,.18),vec2(.08,.89)));
	if((m&64)!=0)c=max(c,stroke(p,vec2(.16,1.),vec2(.84,1.)));
	return c;
}
void fragment(){
	vec2 pixel=UV*vec2(768.,192.);
	vec3 ink=texture(face,UV).rgb;
	if(ignition){
		int s=int(round(clamp(kph,0.,399.)));
		float d=0.;
		for(int i=0;i<3;i++){
			int place=(i==0)?100:((i==1)?10:1);
			if(s>=place || place==1)d=max(d,digit((pixel-vec2(306.+float(i)*55.,31.))/43.,(s/place)%10));
		}
		vec2 q=(pixel-vec2(91.,31.))/42.;
		float g=0.;
		if(gear>0) g=digit(q,gear);
		else if(gear==-2){ // P: no diagonal leg, unlike reverse.
			g=max(stroke(q,vec2(.10,.10),vec2(.10,1.90)),stroke(q,vec2(.88,.10),vec2(.88,1.)));
			g=max(g,max(stroke(q,vec2(.10,.10),vec2(.88,.10)),stroke(q,vec2(.10,1.),vec2(.88,1.))));
		}
		else {
			g=max(stroke(q,vec2(.10,.10),vec2(.10,1.90)),stroke(q,vec2(.88,.10),vec2(.88,gear==0?1.90:.94)));
			if(gear==0)g=max(g,stroke(q,vec2(.10,.10),vec2(.88,1.9)));
			else g=max(g,max(stroke(q,vec2(.10,.10),vec2(.88,.10)),max(stroke(q,vec2(.10,1.),vec2(.88,1.)),stroke(q,vec2(.15,1.),vec2(.90,1.9)))));
		}
		ink=mix(ink,vec3(.88,.95,1.),max(d,g));
		float f=clamp((pixel.x-558.)/168.,0.,1.);
		if(pixel.x>=558. && pixel.x<726. && pixel.y>96. && pixel.y<109. && mod(pixel.x-558.,7.)<5.7 && f<rpm/8000.)
			ink=(f<.76)?vec3(.13,.69,.90):vec3(.99,.17,.095);
		if(lamps>0 && distance(pixel,vec2(212.,17.))<6.5)ink=lamps>=2?vec3(.14,.40,.98):vec3(.08,.70,.32);
		if(braking && distance(pixel,vec2(235.,17.))<6.5)ink=vec3(.98,.15,.10);
		ALBEDO=ink;
	}else ALBEDO=vec3(.012,.016,.021);
}
