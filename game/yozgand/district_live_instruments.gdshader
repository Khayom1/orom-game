shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float face_kind = 0.; // dual strip, speed, RPM, fuel
uniform float speed_kmh=0.;
uniform float speed_ratio=0.;
uniform float rpm_ratio=0.;
uniform float fuel_ratio=0.;
uniform float ignition=0.;
uniform float running=0.;
uniform float beam=0.;
uniform float brakes=0.;
uniform float low_fuel=0.;
uniform float gear=0.; // -2=P, -1=R, 0=N
uniform float panel_ratio=2.5;
float seg(vec2 p, vec2 a, vec2 b, float w) {
	vec2 ab=b-a;float v=clamp(dot(p-a,ab)/max(dot(ab,ab),.000001),0.,1.);
	return 1.-smoothstep(w,w+.012,length(p-(a+v*ab)));
}
float dial(vec2 p,float value) {
	float r=length(p);float rim=1.-smoothstep(.015,.028,abs(r-.44));
	float theta=atan(p.y,p.x);
	float angle=theta;
	if(angle< -2.45)angle+=6.2831853;
	float span=(angle+2.45)/4.9;
	float tick=(1.-smoothstep(.045,.12,abs(fract(span*12.+.5)-.5)))*step(.345,r)*step(r,.414)*step(0.,span)*step(span,1.);
	float needle_angle=-2.45+4.9*clamp(value,0.,1.);
	vec2 point=vec2(cos(needle_angle),sin(needle_angle))*.345;
	float needle=seg(p,vec2(0.),point,.016);
	return max(rim*.45,max(tick*.75,needle));
}
float needle(vec2 p,float value) {
	float angle=-2.45+4.9*clamp(value,0.,1.);
	return seg(p,vec2(0.),vec2(cos(angle),sin(angle))*.345,.016);
}
float digit(vec2 p,int n){
	float a=seg(p,vec2(-.19,.28),vec2(.19,.28),.038);
	float b=seg(p,vec2(.21,.25),vec2(.21,.045),.038);
	float c=seg(p,vec2(.21,-.045),vec2(.21,-.25),.038);
	float d=seg(p,vec2(-.19,-.28),vec2(.19,-.28),.038);
	float e=seg(p,vec2(-.21,-.045),vec2(-.21,-.25),.038);
	float f=seg(p,vec2(-.21,.25),vec2(-.21,.045),.038);
	float g=seg(p,vec2(-.19,0.),vec2(.19,0.),.038);
	float z=0.;
	if(n!=1&&n!=4)z=max(z,a);
	if(n!=5&&n!=6)z=max(z,b);
	if(n!=2)z=max(z,c);
	if(n!=1&&n!=4&&n!=7)z=max(z,d);
	if(n==0||n==2||n==6||n==8)z=max(z,e);
	if(n!=1&&n!=2&&n!=3&&n!=7)z=max(z,f);
	if(n!=0&&n!=1&&n!=7)z=max(z,g);
	return z;
}
float speed_digits(vec2 p){
	int speed=int(clamp(floor(speed_kmh+.5),0.,999.));
	int tens=(speed/10)%10;int ones=speed%10;int hundreds=speed/100;
	float a=hundreds>0?digit(p+vec2(.66,0.),hundreds):0.;
	float b=speed>=10?digit(p,tens):0.;
	return max(a,max(b,digit(p-vec2(.66,0.),ones)));
}
float gear_glyph(vec2 p,int g){
	if(g>0)return digit(p,min(g,9));
	float left=seg(p,vec2(-.2,-.28),vec2(-.2,.28),.035);
	float right=seg(p,vec2(.2,-.28),vec2(.2,.28),.035);
	float top=seg(p,vec2(-.2,.28),vec2(.18,.28),.035);
	float middle=seg(p,vec2(-.2,.02),vec2(.18,.02),.035);
	float upper=seg(p,vec2(.2,.28),vec2(.2,.02),.035);
	if(g==-2)return max(max(left,top),max(middle,upper)); // P
	if(g==-1)return max(max(left,top),max(max(middle,upper),seg(p,vec2(-.02,.02),vec2(.20,-.28),.035))); // R
	return max(max(left,right),seg(p,vec2(-.2,.28),vec2(.2,-.28),.035)); // N
}
void fragment(){
	vec2 uv=UV;
	vec2 p=vec2(uv.x-.5,.5-uv.y);
	float light=.45+.30*ignition+.25*beam;
	vec3 dark=vec3(.017,.020,.023);
	vec3 marks=vec3(.79,.82,.76)*light;
	vec3 amber=vec3(1.,.29,.075)*(.54+.46*ignition);
	vec3 result=dark;
	if(face_kind<.5){
		// Two mechanical-style scales and a small readout; physically in the
		// existing cabin fascia, not a screen-space game overlay.
		vec2 a=vec2((uv.x-.20)*panel_ratio,.5-uv.y);
		vec2 b=vec2((uv.x-.80)*panel_ratio,.5-uv.y);
		result+=marks*(dial(a,speed_ratio)+dial(b,rpm_ratio));
		result=mix(result,amber,max(needle(a,speed_ratio),needle(b,rpm_ratio)));
		vec2 q=vec2((uv.x-.50)*panel_ratio,.5-uv.y);
		result+=vec3(.79,.88,.72)*light*speed_digits(q*2.7);
		result+=marks*gear_glyph((q-vec2(0.,.30))*5.8,int(gear));
		float fuelmask=step(-.30,q.x)*step(q.x,-.30+.60*fuel_ratio)*step(-.42,q.y)*step(q.y,-.35);
		result+=vec3(.63,.77,.48)*fuelmask*light;
		float dots=step(length(q-vec2(-.29,.35)),.035)*low_fuel+step(length(q-vec2(0.,.35)),.035)*brakes;
		result+=vec3(.9,.16,.04)*dots*ignition;
		result+=vec3(.12,.7,.28)*step(length(q-vec2(.29,.35)),.035)*beam;
	}else{
		if(length(p)>.49)discard;
		float value=face_kind<1.5?speed_ratio:(face_kind<2.5?rpm_ratio:fuel_ratio);
		result+=marks*dial(p,value);
		result=mix(result,amber,needle(p,value));
		if(face_kind<1.5)result+=marks*speed_digits(p*3.0+vec2(0.,.5));
		if(face_kind>1.5&&face_kind<2.5)result+=marks*gear_glyph((p+vec2(0.,.17))*4.4,int(gear));
	}
	ALBEDO=result;
	EMISSION=max(vec3(0.),result-dark)*beam*.35;
}
