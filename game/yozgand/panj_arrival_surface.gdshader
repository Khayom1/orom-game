shader_type spatial;
render_mode cull_disabled;
// Reuse the district's single packed surface texture; never bake an extra atlas.
uniform sampler2D aggregate_tile : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool ground_only = false;
varying vec2 street_m;
varying vec2 world_m;
void vertex(){
	street_m=vec2(VERTEX.x,-VERTEX.z);
	world_m=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;
}
vec3 display_color(vec3 c){return OUTPUT_IS_SRGB?c:pow(max(c,vec3(.001)),vec3(2.2));}
float area(vec2 p,vec2 a,vec2 b,vec2 aa){
	vec2 m=smoothstep(a-aa,a+aa,p)*(1.-smoothstep(b-aa,b+aa,p));
	return m.x*m.y;
}
float bars_integral(float a){
	float k=floor(a);return k*.48+clamp(a-k-.16,0.,.48);
}
float lane_x(float s,float side){
	// Existing Chashmasor bypasses: coordinates relative to legacy (280,1572).
	vec4 v=side>0.?vec4(2.35,10.,12.25,13.10):vec4(2.10,8.50,12.2,13.45);
	if(s<2.8)return mix(0.,v.x,s/2.8);
	if(s<8.0)return mix(v.x,v.y,(s-2.8)/5.2);
	if(s<13.0)return mix(v.y,v.z,(s-8.)/5.);
	return mix(v.z,v.w,clamp((s-13.)/6.,0.,1.));
}
void fragment(){
	vec2 p=street_m;
	float ahead=max(p.y,0.);
	float side=p.x<0.?-1.:1.;
	float lane=lane_x(ahead,side);
	float absx=abs(p.x);
	float d=abs(absx-lane);
	float dl=lane_x(ahead-.04,side);
	float dr=lane_x(ahead+.04,side);
	d/=sqrt(1.+pow((dr-dl)*12.5,2.));
	vec3 fine=texture(aggregate_tile,world_m*.77).rgb;
	vec2 q=vec2(.867*world_m.x+.498*world_m.y,-.498*world_m.x+.867*world_m.y);
	vec3 mid=texture(aggregate_tile,q*.117+vec2(.29,.65)).rgb;
	vec3 macro_tex=texture(aggregate_tile,world_m*.0087+vec2(.46,.23)).rgb;
	float chip=fine.r-.5, grit=fine.g-.5, bed=mid.g-.5, weather=macro_tex.g-.5;
	float repair=smoothstep(.563,.626,.60*mid.g+.40*macro_tex.g+.08*grit);
	float seam=mid.b*smoothstep(.49,.65,macro_tex.g)*(1.-.83*repair);
	vec3 asphalt=mix(vec3(.325,.326,.313),vec3(.271,.279,.278),repair);
	asphalt+=vec3(.36*chip+.10*bed+.12*weather-.075*seam);
	vec3 gravel=vec3(.51,.454,.365)+vec3(1.,.95,.83)*(.57*chip+.27*bed+.17*weather+.13*grit);
	vec3 earth=mix(vec3(.506,.467,.331),vec3(.443,.437,.304),smoothstep(.41,.59,mid.g+weather*.29));
	earth+=vec3(1.,.94,.82)*(.27*chip+.12*weather+.105*bed);
	float feather=bed*.55+weather*.32+grit*.10;
	float hw=mix(4.50,2.16,smoothstep(.15,3.75,ahead));
	float edge=smoothstep(hw-.07,hw+.18,d+feather);
	vec3 result=mix(asphalt,gravel,edge);
	float soft_shoulder=smoothstep(hw+.78,hw+2.75,d+bed*1.4+weather*1.1);
	result=mix(result,earth,soft_shoulder);
	float op_rough=.93;
	if(ground_only){
		// Replaces the acres of one flat tan vertex tone around reused buildings.
		float mellow=clamp(.64+bed*.85+weather*.6,.24,.92);
		result=mix(gravel,earth,mellow);
	}else{
		// Feather the hand-off into pre-existing pavement in metres. It is a
		// depth-tested opaque transfer, not transparent road stacked on the level.
		float continuity=clamp((fine.g-.25)*1.17+mid.g*.34,.07,.93);
		if(ahead>19. && smoothstep(19.,25.,ahead)>continuity)discard;
		// Reveal the older pavement inside the hinge. The original approach
		// kerb does not end under a full-width hard-cut rectangle.
		if(ahead<6.5 && smoothstep(.05,6.5,ahead)<continuity)discard;
		vec2 aa=clamp(vec2(fwidth(p.x),fwidth(p.y))*.66,vec2(.003),vec2(.65));
		// One crossing aligned with the existing central civic promenade; divides
		// into two bars over the actual bypass branches, never across bare soil.
		float s=8.9;
		float crossing=area(p,vec2(-19.,s-1.16),vec2(19.,s+1.16),aa);
		float lam=max(aa.x,.012)/.66;
		float u=absx/.66;
		float strip=(bars_integral(u+lam)-bars_integral(u-lam))/(2.*lam);
		float paint=strip*crossing*(1.-smoothstep(hw-.40,hw-.16,d))*mix(.56,.93,smoothstep(.25,.65,fine.g+.13*bed));
		// Level, tactile stone landing on each side of each branch. The shared
		// stock floor remains the walk collider and carries wheels back out.
		float curb_gate=smoothstep(5.2,7.2,ahead)*(1.-smoothstep(16.0,20.,ahead));
		float verge_strip=smoothstep(hw+.04,hw+.17,d)*(1.-smoothstep(hw+1.36,hw+1.63,d))*curb_gate;
		float falloff=smoothstep(hw+1.32,hw+1.76,d);
		float mobility=max(crossing*(1.-smoothstep(15.4,16.0,absx)),1.-falloff);
		if(ahead>3.0 && mobility<continuity)discard;
		// Leave the existing central stone spine intact where the cross-street
		// landings do not intentionally join it at the new zebra crossing.
		float spine=(1.-smoothstep(1.36,1.92,absx))*smoothstep(6.0,9.0,ahead)*(1.-crossing);
		if(spine>continuity)discard;
		float path_area=smoothstep(hw-.08,hw+.03,d)*crossing*(1.-smoothstep(14.85,16.17,absx));
		vec2 grout=p/vec2(.46,.32);
		grout.x+=.5*mod(floor(grout.y),2.);
		vec2 cuts=abs(fract(grout)-.5);
		float block_var=fract(dot(floor(grout),vec2(.481,.613)));
		float joint=smoothstep(.44,.50,max(cuts.x,cuts.y))*(1.-smoothstep(.024,.12,max(aa.x,aa.y)));
		vec3 paving=vec3(.545,.506,.426)+vec3(chip*.29+bed*.18+(block_var-.5)*.078-.115*joint);
		float curb=smoothstep(hw+.10,hw+.19,d)*(1.-smoothstep(hw+.27,hw+.31,d))*curb_gate*(1.-crossing);
		result=mix(result,paving,max(verge_strip,path_area));
		result=mix(result,vec3(.714,.667,.550)+vec3(chip*.29-bed*.05),curb);
		float tile=area(p,vec2(-16.,s-.85),vec2(16.,s+.85),aa)*smoothstep(hw+.08,hw+.15,d)*(1.-smoothstep(hw+.59,hw+.70,d));
		float pips=smoothstep(.26,.61,length(fract(p*9.)-.5));
		result=mix(result,vec3(.621,.482,.257)+vec3(-.038*pips+chip*.17),tile*.86);
		result=mix(result,vec3(.751,.720,.626)+vec3(chip*.13),paint);
		op_rough=mix(.94-.10*repair,.98,edge);
	}
	ALBEDO=display_color(clamp(result,vec3(.033),vec3(.92)));
	ROUGHNESS=op_rough;SPECULAR=.19;
}
