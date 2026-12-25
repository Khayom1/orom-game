shader_type spatial;
render_mode cull_disabled;
#include "res://game/yozgand/panj_surface_detail.gdshaderinc"
#include "res://game/yozgand/paved_after_rain.gdshaderinc"
#include "res://game/yozgand/pavement_photo.gdshaderinc"
// Reuse the district's single packed surface texture; never bake an extra atlas.
uniform sampler2D aggregate_tile : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool ground_only = false;
// Initialized with the same constants that classify native contact in Panj.
uniform vec4 approach_stations = vec4(2.8,8.,13.,19.);
uniform vec4 approach_east = vec4(2.35,10.,12.25,13.10);
uniform vec4 approach_west = vec4(2.10,8.50,12.2,13.45);
uniform vec4 approach_asphalt = vec4(.15,3.75,4.50,2.16);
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
	vec4 v=side>0.?approach_east:approach_west;
	vec4 k=approach_stations;
	if(s<k.x)return mix(0.,v.x,s/k.x);
	if(s<k.y)return mix(v.x,v.y,(s-k.x)/(k.y-k.x));
	if(s<k.z)return mix(v.y,v.z,(s-k.y)/(k.z-k.y));
	return mix(v.z,v.w,clamp((s-k.z)/(k.w-k.z),0.,1.));
}
// Site-authored landscaped margins. Shapes match the in-game public
// plaza and the eight replaced ground footprints of the installed grove.
float civic_lawn(vec2 m, vec2 at, vec2 half_span) {
	vec2 t=(m-at)/half_span;
	return 1.-smoothstep(.69,1.31,dot(t,t));
}
float ground_duff(vec2 m, vec2 at, float r) {
	vec2 t=m-at;
	return 1.-smoothstep(.31,1.0,dot(t,t)/(r*r));
}
void fragment(){
	vec2 p=street_m;
	vec2 local_span=fwidth(p); // before discontinuous coverage/discard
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
	vec3 asphalt=mix(vec3(.342,.340,.326),vec3(.283,.284,.275),repair);
	asphalt+=vec3(.36*chip+.10*bed+.12*weather-.075*seam);
	vec3 gravel=vec3(.51,.454,.365)+vec3(1.,.95,.83)*(.57*chip+.27*bed+.17*weather+.13*grit);
	vec3 earth=mix(vec3(.506,.467,.331),vec3(.443,.437,.304),smoothstep(.41,.59,mid.g+weather*.29));
	earth+=vec3(1.,.94,.82)*(.27*chip+.12*weather+.105*bed);
	float feather=bed*.55+weather*.32+grit*.10;
	float hw=mix(approach_asphalt.z,approach_asphalt.w,smoothstep(approach_asphalt.x,approach_asphalt.y,ahead));
	float edge=smoothstep(hw-.07,hw+.18,d+feather);
	vec3 result=mix(asphalt,gravel,edge);
	float soft_shoulder=smoothstep(hw+.78,hw+2.75,d+bed*1.4+weather*1.1);
	result=mix(result,earth,soft_shoulder);
	float op_rough=.93;
	float op_spec=.19;
	float wet_relief=1.0;
	float near_coverage=panj_detail_coverage(world_m);
	vec2 photo_uv=road_photo_uv(world_m,bed,weather);
	vec2 photo_dx=dFdx(photo_uv),photo_dy=dFdy(photo_uv);
	vec3 geom_dx=dFdx(VERTEX),geom_dy=dFdy(VERTEX);
	vec2 world_dx=dFdx(world_m),world_dy=dFdy(world_m);
	float photo_strength=road_photo_coverage(world_dx,world_dy)*(1.-soft_shoulder);
	vec4 study=vec4(.5,.5,.5,.9);
	bool photo_active=road_photo_ready && !ground_only && photo_strength>.001;
	float pavement_detail_mask=1.;
	float paint_coverage=0.;
	if(ground_only){
		// Tended lawn flanks the public promenade. The outer banks stay
		// drier and bridge into the district's silt; no duplicated turf mesh.
		float mellow=clamp(.72+bed*.90+weather*.6,.23,.94);
		result=mix(gravel,earth,mellow);
		float median=max(civic_lawn(p,vec2(-5.65,25.5),vec2(4.35,17.0)),
			civic_lawn(p,vec2(6.05,26.2),vec2(4.57,16.4)));
		float outer=max(civic_lawn(p,vec2(-23.9,19.0),vec2(10.2,12.3)),
			civic_lawn(p,vec2(26.7,25.2),vec2(9.7,13.4)));
		float grows=smoothstep(.10,.84,max(median,.84*outer)+.50*bed+.28*weather);
		grows*=smoothstep(1.9,6.4,ahead)*smoothstep(1.55,2.97,absx);
		vec3 stubble=mix(vec3(.338,.366,.225),vec3(.468,.462,.299),
			smoothstep(.37,.61,mid.g+.37*weather));
		stubble+=vec3(1.,1.02,.78)*(.37*chip+.12*grit+.18*weather);
		result=mix(result,stubble,grows*.96);
		float roots=0.;
		if(ahead>2.9 && ahead<31. && absx<25.){
			// Exact in-game grove bases from legacy 280 east, 1572 north.
			roots=max(ground_duff(p,vec2(-20.,5.38),1.64),ground_duff(p,vec2(-12.93,5.63),1.39));
			roots=max(roots,max(ground_duff(p,vec2(14.20,6.11),1.54),ground_duff(p,vec2(22.22,5.90),1.82)));
			roots=max(roots,max(ground_duff(p,vec2(-6.91,17.91),1.46),ground_duff(p,vec2(8.15,18.73),1.30)));
			roots=max(roots,max(ground_duff(p,vec2(-6.45,25.66),1.61),ground_duff(p,vec2(6.67,24.65),1.47)));
		}
		float soil_leaf=smoothstep(.2,.91,roots+.30*bed+.15*chip);
		vec3 bark_soil=vec3(.363,.314,.234)+vec3(1.,.92,.72)*(.48*chip+.19*grit+.14*bed);
		result=mix(result,bark_soil,soil_leaf*.86);
	}else{
		// Feather the hand-off into pre-existing pavement in metres. It is a
		// depth-tested opaque transfer, not transparent road stacked on the level.
		float continuity=clamp((fine.g-.25)*1.17+mid.g*.34,.07,.93);
		if(ahead>19. && smoothstep(19.,25.,ahead)>continuity)discard;
		// Reveal the older pavement inside the hinge. The original approach
		// kerb does not end under a full-width hard-cut rectangle.
		if(ahead<6.5 && smoothstep(.05,6.5,ahead)<continuity)discard;
		vec2 aa=clamp(local_span*.66,vec2(.003),vec2(.65));
		// One crossing aligned with the existing central civic promenade; divides
		// into two bars over the actual bypass branches, never across bare soil.
		float s=8.9;
		float crossing=area(p,vec2(-19.,s-1.16),vec2(19.,s+1.16),aa);
		float falloff=smoothstep(hw+1.32,hw+1.76,d);
		float mobility=max(crossing*(1.-smoothstep(15.4,16.0,absx)),1.-falloff);
		if(ahead>3.0 && mobility<continuity)discard;
		// Leave the existing central stone spine intact where the cross-street
		// landings do not intentionally join it at the new zebra crossing.
		float spine=(1.-smoothstep(1.36,1.92,absx))*smoothstep(6.0,9.0,ahead)*(1.-crossing);
		if(spine>continuity)discard;
		// UV gradients were computed above the discard: rejected approach
		// pixels no longer read either 2K pavement texture.
		if(photo_active){
			study=road_photo_sample(photo_uv,photo_dx,photo_dy,edge);
			result=road_photo_colour(result,study,edge,photo_strength);
		}
		float lam=max(aa.x,.012)/.66;
		float u=absx/.66;
		float strip=(bars_integral(u+lam)-bars_integral(u-lam))/(2.*lam);
		float paint=strip*crossing*(1.-smoothstep(hw-.40,hw-.16,d))*mix(.56,.93,smoothstep(.25,.65,fine.g+.13*bed));
		if(photo_active)paint*=road_photo_paint_wear(study,photo_strength);
		paint_coverage=paint;
		// Level, tactile stone landing on each side of each branch. The shared
		// stock floor remains the walk collider and carries wheels back out.
		float curb_gate=smoothstep(5.2,7.2,ahead)*(1.-smoothstep(16.0,20.,ahead));
		float verge_strip=smoothstep(hw+.04,hw+.17,d)*(1.-smoothstep(hw+1.36,hw+1.63,d))*curb_gate;
		float path_area=smoothstep(hw-.08,hw+.03,d)*crossing*(1.-smoothstep(14.85,16.17,absx));
		vec2 grout=p/vec2(.46,.32);
		grout.x+=.5*mod(floor(grout.y),2.);
		vec2 cuts=abs(fract(grout)-.5);
		float block_var=fract(dot(floor(grout),vec2(.481,.613)));
		float joint=smoothstep(.44,.50,max(cuts.x,cuts.y))*(1.-smoothstep(.024,.12,max(aa.x,aa.y)));
		vec3 paving=vec3(.545,.506,.426)+vec3(chip*.29+bed*.18+(block_var-.5)*.078-.115*joint);
		// Continuous worn stone over a dark, visually recessed gutter seam;
		// both stop at the two true zebra landings, not at random intervals.
		float border=smoothstep(hw+.065,hw+.15,d)*(1.-smoothstep(hw+.26,hw+.325,d));
		float lip=smoothstep(hw-.095,hw-.025,d)*(1.-smoothstep(hw+.07,hw+.12,d));
		float curb=border*curb_gate*(1.-crossing);
		float swale=lip*curb_gate*(1.-crossing);
		float curb_coord=ahead*1.23+max(0.,absx-.15)*.4;
		float section=(1.-smoothstep(.01,.048,abs(fract(curb_coord+.22)-.5)))*(1.-smoothstep(.035,.15,aa.y));
		float scuff=smoothstep(.56,.78,fine.g+bed*.18);
		vec3 coping=vec3(.631,.595,.506)+vec3(chip*.27-bed*.07-.116*section-.083*scuff);
		vec3 gutter=vec3(.395,.367,.315)+vec3(chip*.40+bed*.16);
		result=mix(result,paving,max(verge_strip,path_area));
		result=mix(result,gutter,swale*.59);
		result=mix(result,coping,curb);
		// Existing pedestrian paving/curbs/tactile tiles keep their stone relief.
		pavement_detail_mask=(1.-max(max(verge_strip,path_area),max(curb,swale*.59)));
		float tile=area(p,vec2(-16.,s-.85),vec2(16.,s+.85),aa)*smoothstep(hw+.08,hw+.15,d)*(1.-smoothstep(hw+.59,hw+.70,d));
		float pip_fade=1.-smoothstep(.019,.088,length(local_span));
		float pips=mix(.48,smoothstep(.26,.61,length(fract(p*9.)-.5)),pip_fade);
		result=mix(result,vec3(.621,.482,.257)+vec3(-.038*pips+chip*.17),tile*.86);
		pavement_detail_mask*=1.-tile*.86;
		result=mix(result,vec3(.751,.720,.626)+vec3(chip*.13),paint);
		op_rough=mix(.94-.10*repair,.98,edge);
		if(photo_active)op_rough=road_photo_roughness(op_rough,study,edge,photo_strength*pavement_detail_mask*(1.-paint));
		// Follow the two actual branch centrelines, not a world-space stripe.
		float bare=pavement_detail_mask*(1.-edge)*(1.-paint);
		float wheel=(1.-smoothstep(.12,.46,abs(d+.15*bed-.74)))*bare;
		op_rough=max(.53,op_rough-.065*wheel);
		op_spec=mix(op_spec,.33+.025*wheel,bare);
		if(district_pavement_wetness>0.0){
			float allowed=smoothstep(3.9,6.5,ahead)*(1.-smoothstep(18.,19.,ahead))
				*(1.-smoothstep(hw-.48,hw-.18,d))*(1.-clamp(crossing,0.,1.));
			float film=rain_paving_film(allowed,mid.g,macro_tex.g,mid.r);
			result*=mix(1.,.54,film);
			vec3 optics=rain_paving_optics(film,near_coverage);
			op_rough=mix(op_rough,optics.x,film);
			op_spec=mix(op_spec,optics.y,film);
			wet_relief=optics.z;
		}
	}
	// Weathered stone and dust show at foot level, not an enlarged atlas.
	float legacy_share=(!road_photo_ready || ground_only)?1.:max(soft_shoulder,1.-pavement_detail_mask);
	if(legacy_share>.001 && near_coverage>.001){
		vec4 photo=panj_detail_sample(world_m);
		float relief=(ground_only ? .69 : mix(.23,.60,edge))*near_coverage*legacy_share;
		result+=vec3(1.,.96,.84)*((photo.r-.5)*.37*relief);
		NORMAL=road_photo_normal(NORMAL,geom_dx,geom_dy,world_dx,world_dy,photo,relief*wet_relief);
	}
	if(photo_active){
		float relief=mix(.42,.74,edge)*photo_strength*pavement_detail_mask*(1.-paint_coverage*.76);
		NORMAL=road_photo_normal(NORMAL,geom_dx,geom_dy,photo_dx,photo_dy,study,relief*wet_relief);
	}
	ALBEDO=display_color(clamp(result,vec3(.033),vec3(.92)));
	ROUGHNESS=op_rough;SPECULAR=op_spec;
}
