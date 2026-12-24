shader_type sky;
// Real distant DEM angular layers. Day radiance uses a static regional
// ground/sky split, not a camera, SSR or reflections of individual houses.
uniform sampler2D valley_horizon : filter_linear,repeat_enable;
// Only the private visit uses this. Static spatial noise: no TIME, texture
// reads, volume raymarch or per-frame radiance invalidation.
uniform vec4 sky_zenith : source_color = vec4(.26,.48,.72,1.);
uniform vec4 sky_in_mist : source_color = vec4(.77,.86,.9,1.);
uniform vec4 soil_horizon : source_color = vec4(.66,.70,.68,1.);
uniform vec4 cloud_lit : source_color = vec4(.95,.94,.91,1.);
uniform vec4 cloud_under : source_color = vec4(.66,.69,.75,1.);
uniform vec4 sun_tint : source_color = vec4(1.,.89,.7,1.);
uniform vec3 sun_position = vec3(.42,.75,.5);
uniform float cloud_strength=.54;
uniform float sun_strength=.46;
uniform bool clear_day=false;
// Only the district clock sets this; all stock day/night and art presets remain exact.
uniform float clock_sky_bridge=0.0;
// Single, world-fixed angular lookup from a raycast through the historical 60 m DEM.
// Only inside the measured clear-day ridge tint; no fake geometry or new peaks.
// Angular, world-fixed clear-day cloud optics; no camera origin, TIME or
// animation invalidations. The same optical depth drives sky and IBL.
uniform bool regional_clouds=false;
uniform sampler2D regional_cloud_optics : filter_linear_mipmap, repeat_enable;
uniform bool ultra_ridge_relief=false;
uniform sampler2D ridge_relief : hint_default_black,filter_linear_mipmap,repeat_enable;

float shash(vec2 p){
	vec3 q=fract(vec3(p.xyx)*vec3(.1031,.11369,.13787));
	q+=dot(q,q.yzx+19.37);
	return fract((q.x+q.y)*q.z);
}
float field(vec2 p){
	vec2 i=floor(p),f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(shash(i),shash(i+vec2(1.,0.)),f.x),mix(shash(i+vec2(0.,1.)),shash(i+vec2(1.,1.)),f.x),f.y);
}
// Two fixed, world-oriented layers. Projecting a plane against the eye
// direction gives natural foreshortening instead of sticking clouds to the
// camera. The existing cubemap bakes the same cloud direction once.
float daylight_banks(vec2 p) {
	vec2 bend=vec2(field(p*.52+vec2(14.0,8.0)),field(p*.62-vec2(6.0,1.5)));
	vec2 q=p+(bend-.5)*.66;
	return field(q)*.54+field(q*2.09+vec2(3.0,-7.0))*.27
		+field(q*4.28+11.3)*.13+field(q*8.7-5.2)*.06;
}

vec3 daylight_atmosphere(vec3 ray, bool background_pass) {
	float y=max(ray.y,0.);
	float altitude=1.-exp(-3.75*y);
	float sun_angle=max(dot(normalize(sun_position),ray),0.);
	vec3 horizon_glow=mix(sky_in_mist.rgb,vec3(1.,.91,.77),.18*pow(sun_angle,7.));
	vec3 c=mix(horizon_glow,sky_zenith.rgb,altitude);
	c=mix(c,soil_horizon.rgb*.82,smoothstep(-.014,.24,-ray.y));
	// The cubemap used to mirror pale *sky* even when a reflection vector
	// pointed at the ground. Paint, glass and polished metal need a readable
	// land/sky boundary. Use the regional horizon, not an invented streetscape.
	if (!background_pass) {
		// The LDR source and scaling bound every ridge to [0,.18].
		// Outside the possible smoothstep interval, the original ground
		// weight is exactly one/zero: skip atan and the texture lookup.
		float ground=0.;
		if (ray.y<=-.045) {
			ground=1.;
		} else if (ray.y<.215) {
			float u=atan(ray.x,-ray.z)/6.2831853+.5;
			vec3 peaks=texture(valley_horizon,vec2(u,.5)).rgb*.18;
			float ridge=max(peaks.r,max(peaks.g,peaks.b));
			ground=1.-smoothstep(ridge-.045,ridge+.035,ray.y);
		}
		// Muted summer fields/road aggregate, bounded so shaded glass is not black.
		vec3 land=mix(sky_in_mist.rgb*vec3(.29,.26,.20),sky_in_mist.rgb*vec3(.50,.52,.44),smoothstep(-.45,.06,ray.y));
		c=mix(c,land,ground);
	}
	if (regional_clouds && y>.027) {
		// Avoid implicit azimuth derivatives at the +/-PI texture wrap; they
		// would pick the coarsest mip and draw a vertical seam.
		float u=atan(ray.x,-ray.z)/6.2831853+.5;
		float v=asin(clamp(y,0.,1.))/1.5707963;
		// Explicit LOD also handles the mip footprint of cubemap capture
		// independently from the higher-resolution visible sky.
		float lod=background_pass ? 0.0 : 1.8;
		vec3 optics=textureLod(regional_cloud_optics,vec2(u,clamp(v,.002,.998)),lod).rgb;
		// Static upper-hemisphere extinction from a CC0 sky study. The archive
		// supplies form, not sunset light, photographed ground or a second sun.
		float atmosphere=smoothstep(.035,.32,y);
		float silver=(1.-optics.r)*pow(sun_angle,5.);
		c=mix(c,cloud_lit.rgb,optics.b*(.12+.16*atmosphere));
		float lit=clamp(.045+optics.g*.91+silver*.19,0.,1.);
		vec3 shadowed=mix(cloud_under.rgb*.81,cloud_under.rgb,.49*(1.-atmosphere));
		vec3 vapor=mix(shadowed,cloud_lit.rgb,lit);
		c=mix(c,vapor,optics.r*(.80+.16*atmosphere)*clamp(cloud_strength/.43,0.,1.));
	} else if (!regional_clouds && y>.06) {
		vec2 axes=vec2(dot(ray.xz,vec2(.92,-.39)),dot(ray.xz,vec2(.39,.92)));
		// Smoothstep's weight is exactly zero until the original .08 boundary.
		// Avoid both noise fields below it, without changing any cloudy pixel.
		if (y>.08) {
			vec2 upper=axes/max(.15,y+.19)*vec2(1.75,3.55)+vec2(-9.4,7.17);
			float veil=field(upper)*.74+field(upper*2.2+15.1)*.26;
			float cirrus=smoothstep(.57,.78,veil)*smoothstep(.08,.34,y);
			c=mix(c,mix(c,cloud_lit.rgb,.7),cirrus*.21);
		}
		// Broken lower banks: keep the original weight, exactly zero below .06.
		vec2 lower=axes/max(.13,y+.09)*vec2(1.17,1.89)+vec2(17.15,-9.40);
		float thick=daylight_banks(lower);
		float dense=smoothstep(.525,.690,thick);
		float edge=smoothstep(.504,.591,thick);
		float low_mask=smoothstep(.06,.20,y);
		float rim=edge*(1.-dense)*pow(sun_angle,3.);
		vec3 cloud=mix(cloud_under.rgb,cloud_lit.rgb,smoothstep(.09,.60,y)*.29 + dense*.55 + rim*.23);
		c=mix(c,cloud,edge*low_mask*cloud_strength);
	}
	if (background_pass && ray.y>-.10){
		// Narrow solar disk inside a broader, faint sky glow.
		c+=sun_tint.rgb*sun_strength*(.16*pow(sun_angle,25.)+.73*smoothstep(.99976,.99994,sun_angle));
	}
	return c;
}

vec3 twilight_atmosphere(vec3 ray, bool background_pass) {
	float h=ray.y;
	vec3 c=mix(sky_in_mist.rgb,sky_zenith.rgb,pow(clamp(h,0.,1.),.67));
	c=mix(c,mix(soil_horizon.rgb,soil_horizon.rgb*.77,smoothstep(.0,1.,-h)),smoothstep(-.015,.16,-h));
	if (background_pass) {
		if (h>.098 && cloud_strength>.01) {
			vec2 p=ray.xz/max(.20,h+.17);
			p=p*vec2(1.81,2.64)+vec2(12.1,-16.9);
			float thick=field(p)*.65+field(vec2(p.x+p.y*.17,p.y)*2.1+vec2(9.2,5.1))*.25+field(p*4.5+15.2)*.10;
			float cloud=smoothstep(.56,.74,thick)*smoothstep(.098,.29,h)*cloud_strength;
			vec3 shift=mix(cloud_under.rgb,cloud_lit.rgb,smoothstep(.53,.77,thick));
			c=mix(c,shift,cloud);
		}
		if (sun_strength>.001 && h>-.10){
			float d=clamp(dot(normalize(sun_position),ray),0.,1.);
			c+=sun_tint.rgb*sun_strength*(.18*pow(d,60.)+.74*smoothstep(.99972,.99991,d));
		}
	}
	return c;
}

// In the short clock hand-off, the body of the sky uses one shared gradient.
// There is still one cloud family and at most one skyline lookup per pixel.
// The real ridge silhouette remains present even at the exact midpoint.
vec3 clock_bridge_sky(vec3 ray) {
	float h=ray.y;
	return mix(
		mix(sky_in_mist.rgb,sky_zenith.rgb,pow(clamp(h,0.,1.),.67)),
		mix(soil_horizon.rgb,soil_horizon.rgb*.77,smoothstep(.0,1.,-h)),
		smoothstep(-.015,.16,-h));
}

vec3 clock_ridges(vec3 c, vec3 masks) {
	float loss=max(masks.r*.30,max(masks.g*.22,masks.b*.14));
	return c*(1.-loss);
}

void sky(){
	vec3 c=vec3(0.);
	if (clock_sky_bridge<1.) {
		if(clear_day) c=daylight_atmosphere(EYEDIR,!AT_CUBEMAP_PASS);
		else c=twilight_atmosphere(EYEDIR,!AT_CUBEMAP_PASS);
	}
	vec3 bridge=vec3(0.);
	if (clock_sky_bridge>0.) bridge=clock_bridge_sky(EYEDIR);
	bool day_ridge=clear_day && EYEDIR.y<.19;
	bool late_ridge=!clear_day && EYEDIR.y<.075;
	bool bridge_ridge=clock_sky_bridge>0. && EYEDIR.y<.19;
	if(!AT_CUBEMAP_PASS && EYEDIR.y>-.065 && (day_ridge || late_ridge || bridge_ridge)){
		float u=atan(EYEDIR.x,-EYEDIR.z)/6.2831853+.5;
		float elevation=atan(EYEDIR.y,length(EYEDIR.xz));
		vec3 profile=texture(valley_horizon,vec2(u,.5)).rgb*.18;
		vec3 presence=step(vec3(.001),profile)*smoothstep(-.062,-.009,elevation);
		vec3 masks=(vec3(1.)-smoothstep(profile-vec3(.0016),profile+vec3(.0016),vec3(elevation)))*presence;
		if (bridge_ridge) bridge=clock_ridges(bridge,masks);
		if(day_ridge && clock_sky_bridge<1.){
			vec3 haze=sky_in_mist.rgb;
			c=mix(c,haze*vec3(.79,.85,.90),masks.b*.68);
			c=mix(c,haze*vec3(.70,.77,.82),masks.g*.76);
			c=mix(c,haze*vec3(.61,.69,.74),masks.r*.78);
			if(ultra_ridge_relief && max(masks.r,max(masks.g,masks.b))>.002){
				vec3 strata=texture(ridge_relief,vec2(u,clamp((elevation+.065)/.25,.004,.996))).rgb;
				float shape=(strata.r-.5)*2.;
				float range=clamp(strata.g,0.,1.);
				float opacity=max(masks.r,max(masks.g*.87,masks.b*.66))*strata.b;
				c+=haze*(shape*(.132-.076*range)) * opacity;
			}
		} else if(late_ridge && clock_sky_bridge<1.) {
			float loss=max(masks.r*.34,max(masks.g*.25,masks.b*.15));
			float contrast=cloud_strength>.01 ? 1. : .82;
			c*=1.-loss*contrast;
		}
	}
	COLOR=max(mix(c,bridge,clock_sky_bridge),vec3(0.));
}
