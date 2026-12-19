shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Offline octahedral radiance from the actual day district, photographed beside
// the two parked Opels. No scene-color copy, capture viewport or dynamic mirror.
uniform sampler2D parking_environment : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 enamel : source_color = vec4(.455,.486,.494,1.);
uniform float metallic = .5;
uniform float roughness = .32;
uniform float specular = .5;
uniform bool local_day = true;
varying vec3 point_m;

void vertex() {
	point_m=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}

vec2 oct_uv(vec3 d) {
	d/=max(abs(d.x)+abs(d.y)+abs(d.z),.00001);
	vec2 p=d.xz;
	if(d.y<0.) p=(1.-abs(p.yx))*mix(vec2(-1.),vec2(1.),step(vec2(0.),p));
	return p*.5+.5;
}

void fragment() {
	ALBEDO=enamel.rgb;
	METALLIC=metallic;
	ROUGHNESS=roughness;
	SPECULAR=specular;
	RADIANCE=vec4(0.);
	if(local_day) {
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
			RADIANCE=vec4(local,weight);
		}
	}
}
