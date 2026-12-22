shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Opaque paint only. Installed lazily on a damaged car's authored paint
// slots; clean cars never draw this shader. No additional surface pass.
uniform sampler2D parking_environment : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 enamel : source_color = vec4(.455,.486,.494,1.);
uniform float metallic = .5;
uniform float roughness = .32;
uniform float specular = .5;
uniform bool local_day = true;
uniform bool use_lane = false;
uniform float coat = 0.0;
uniform float coat_roughness = .12;
uniform mat4 paint_to_car;
uniform vec4 impact_front;
uniform vec4 impact_rear;
uniform vec4 impact_left;
uniform vec4 impact_right;
varying vec3 point_m;
varying vec3 paint_m;

void vertex() {
	point_m=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	paint_m=(paint_to_car*vec4(VERTEX,1.)).xyz;
}

vec2 oct_uv(vec3 d) {
	d/=max(abs(d.x)+abs(d.y)+abs(d.z),.00001);
	vec2 p=d.xz;
	if(d.y<0.) p=(1.-abs(p.yx))*mix(vec2(-1.),vec2(1.),step(vec2(0.),p));
	return p*.5+.5;
}

// Signed widthwise scraping lines with irregular edges, spread and contrast
// increase with the received impact, in metre-space across both model LODs.
vec2 scrape_finish(vec4 impact, bool along_side) {
	if(impact.w<=0.) return vec2(0.);
	vec3 d=paint_m-impact.xyz;
	float depth=along_side ? d.x : d.z;
	vec2 p=vec2(along_side ? d.z : d.x,d.y);
	float fade=1.-smoothstep(.22,.65,abs(depth));
	float width=mix(.36,.91,impact.w);
	float height=mix(.135,.285,impact.w);
	vec2 uv=p/vec2(width,height);
	float radial=dot(uv,uv);
	if(radial>=1.12 || fade<=0.) return vec2(0.);
	float r=impact.w;
	float envelope=(1.-smoothstep(.27,1.07,radial))*fade;
	float skew=p.y-.107*p.x;
	float irregular=sin(52.*p.x+8.*p.y)*.018+sin(103.*p.x)*.005;
	float line_a=1.-smoothstep(.005,.026,abs(skew+.037+irregular));
	float line_b=1.-smoothstep(.003,.018,abs(skew-.025-irregular));
	float line_c=1.-smoothstep(.002,.014,abs(skew-.067+irregular));
	return vec2(envelope*r, envelope*(line_a*.94+line_b*.70+line_c*.45)*sqrt(r));
}

void fragment() {
	ALBEDO=enamel.rgb;
	METALLIC=metallic;
	ROUGHNESS=roughness;
	SPECULAR=specular;
	vec2 front=scrape_finish(impact_front,false);
	vec2 rear=scrape_finish(impact_rear,false);
	vec2 left=scrape_finish(impact_left,true);
	vec2 right=scrape_finish(impact_right,true);
	vec2 damage=max(max(front,rear),max(left,right));
	ALBEDO*=1.-damage.x*.47;
	ALBEDO=mix(ALBEDO,enamel.rgb*.66+vec3(.112,.109,.103),clamp(damage.y,0.,1.)*.9);
	ROUGHNESS=mix(roughness,.83,clamp(damage.x+damage.y*.55,0.,1.));
	CLEARCOAT=coat*(1.-max(damage.x,damage.y));
	CLEARCOAT_ROUGHNESS=coat_roughness;
	RADIANCE=vec4(0.);
	if(use_lane && local_day) {
		vec2 a=vec2(-133.158,-11.868),b=vec2(-165.475,-9.554);
		vec2 da=point_m.xz-a,db=point_m.xz-b;
		float a2=dot(da,da),b2=dot(db,db);
		float d2=min(a2,b2);
		// No old house reflection on the highway: fade back into stock sky
		// between 7 and 15 metres from the capture, with no probe seam.
		if(d2<225.) {
			float second=step(b2,a2);
			float weight=(1.-smoothstep(49.,225.,d2))*.96;
			vec3 ray=normalize(mat3(INV_VIEW_MATRIX)*reflect(-normalize(VIEW),normalize(NORMAL)));
			vec2 uv=oct_uv(ray);
			// Each 132x132 island consists of an independent 128² mip-safe image
			// with two extra border texels; use no remote-lane colour outside it.
			uv=(vec2(2.)+uv*128.)/132.;
			uv.x=(uv.x+second)*.5;
			// Bodywork is enamel, not a mirror: soften the baked reflections.
			vec3 local=textureLod(parking_environment,uv,1.15).rgb;
			RADIANCE=vec4(local,weight*(1.-max(damage.x,damage.y)));
		}
	}
}
