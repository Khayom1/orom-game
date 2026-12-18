shader_type sky;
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
void sky(){
	float h=EYEDIR.y;
	vec3 c=mix(sky_in_mist.rgb,sky_zenith.rgb,pow(clamp(h,0.,1.),.67));
	c=mix(c,mix(soil_horizon.rgb,soil_horizon.rgb*.77,smoothstep(.0,1.,-h)),smoothstep(-.015,.16,-h));
	if (!AT_CUBEMAP_PASS) {
		if (h>.098 && cloud_strength>.01) {
			vec2 p=EYEDIR.xz/max(.20,h+.17);
			p=p*vec2(1.81,2.64)+vec2(12.1,-16.9);
			float thick=field(p)*.65+field(vec2(p.x+p.y*.17,p.y)*2.1+vec2(9.2,5.1))*.25+field(p*4.5+15.2)*.10;
			float cloud=smoothstep(.56,.74,thick)*smoothstep(.098,.29,h)*cloud_strength;
			vec3 shift=mix(cloud_under.rgb,cloud_lit.rgb,smoothstep(.53,.77,thick));
			c=mix(c,shift,cloud);
		}
		if (sun_strength>.001 && h>-.10){
			float d=clamp(dot(normalize(sun_position),EYEDIR),0.,1.);
			c+=sun_tint.rgb*sun_strength*(.18*pow(d,60.)+.74*smoothstep(.99972,.99991,d));
		}
	}
	COLOR=max(c,vec3(0.));
}
