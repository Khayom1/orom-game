shader_type spatial;
render_mode cull_disabled;
uniform sampler2D aggregate_tile : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool north_verge_finish = true;
varying vec2 ground_uv;
varying vec2 physical_uv;
varying vec4 tint;
varying vec2 kind_width;
void vertex(){
	ground_uv=VERTEX.xz; physical_uv=UV; kind_width=UV2; tint=COLOR;
}
float h(vec2 p){return fract(sin(dot(mod(p,4096.0),vec2(127.1,311.7)))*43758.5453);}
vec3 to_working(vec3 rgb) {return OUTPUT_IS_SRGB?rgb:pow(max(rgb,vec3(0.0001)),vec3(2.2));}
void fragment(){
	vec2 p=ground_uv;
	float style=kind_width.x;
	float hw=max(kind_width.y,.1);
	float x=physical_uv.x;
	float dd=max(fwidth(p.x),fwidth(p.y));
	// One packed tile, three filtered fetches. No per-fragment multi-octave sin/hash
	// on streets: mip filtering handles grazing angles and distance.
	vec3 grit=texture(aggregate_tile,p*.54).rgb;
	vec2 warp=vec2(.85749*p.x+.51450*p.y,-.51450*p.x+.85749*p.y);
	vec3 coarse=texture(aggregate_tile,warp*.092+vec2(.37,.71)).rgb;
	vec3 broad=texture(aggregate_tile,p*.015+vec2(.51,.11)).rgb;
	float g=grit.r-.5, body=coarse.g-.5, cloud=broad.g-.5;
	float stone=grit.g-.5;
	float edge=abs(x)/hw;
	float oblique=1.-smoothstep(.12,.75,dd);
	vec3 soil=vec3(.476,.408,.315);
	float rough=.94, spec=.16;
	if(style>1.1){
		if(!north_verge_finish){discard;}
		soil=tint.rgb;
		spec=.035;
	}
	else if(style<.18){
		// Bleached asphalt base, binder repairs and dark fine crazing. The patch mask
		// is continuous across segment ends; no repeated rectangles or decal draws.
		float rem=coarse.g*.66+broad.g*.34+.055*(grit.g-.5);
		float patch=smoothstep(.608,.632,rem);
		float lip=1.-smoothstep(.0,.014,abs(rem-.618));
		float crack=coarse.b*smoothstep(.46,.69,broad.g)*(1.-patch*.85);
		vec3 worn=vec3(.339,.334,.308);
		soil=mix(worn,vec3(.237,.241,.231),patch);
		soil-=vec3(.030)*lip+vec3(.12)*crack;
		soil+=vec3(.33*g+.105*body+.07*cloud);
		float grit_bank=smoothstep(.70,1.01,edge+body*.52);
		soil=mix(soil,vec3(.487,.431,.338)+vec3(g*.36),grit_bank*.65);
		rough=mix(.90,.81,patch);
	}else if(style<.39){
		// Compacted fine loess between unbound gravel. Tracks lock to a real vehicle
		// gauge rather than to world UV; at forks they disappear into the common bed.
		float compact=tint.a;
		float wheelpos=clamp(hw*.42,.64,.98);
		float offset=body*.45+cloud*.65;
		float wheel=1.-smoothstep(.12,.52,abs(abs(x+offset)-wheelpos));
		wheel*=compact*(style<.32?1.:0.);
		float bank=smoothstep(.58,1.03,edge+body*.53);
		float edge_silt=smoothstep(.79,1.02,edge+stone*.24+body*.25);
		float bare=smoothstep(.56,.68,coarse.g*.8+broad.g*.2+stone*.07);
		soil=mix(vec3(.522,.462,.363),vec3(.634,.548,.418),clamp(.38+broad.g*.36+body*.9,0.,1.));
		soil=mix(soil,vec3(.441,.384,.292),bare*.54);
		soil=mix(soil,vec3(.448,.394,.305),wheel*(.34+.18*broad.r));
		soil+=vec3(1.,.91,.78)*(g*(.44+.37*bank-.18*wheel)+.11*body+.13*cloud+.09*stone);
		soil=mix(soil,vec3(.477,.414,.312)+vec3(g*.6+body*.10),edge_silt*.59);
		rough=mix(.99,.86,wheel*.70);
	}else if(style<.55){
		// Coarser angular aggregate and silt on the shoulder/rill bed, no decals.
		soil=vec3(.462,.404,.309)+vec3(1.,.94,.82)*(g*.74+stone*.16+body*.16+cloud*.16);
	}else if(style<.75){
		float row_fade=1.-smoothstep(.15,1.,max(fwidth(physical_uv.x),.001));
		float row=.5+.5*cos(x*5.2+.7*sin(physical_uv.y*.032));
		float belt=.5+.5*cos(x*.29+.16*sin(physical_uv.y*.042));
		vec2 strip=vec2(x/15., physical_uv.y/95.);strip.y+=h(vec2(floor(strip.x),5.5))*.78;
		float choice=h(floor(strip));
		vec3 crop=mix(vec3(.53,.59,.36),vec3(.36,.445,.245),smoothstep(.12,.48,choice));
		crop=mix(crop,vec3(.61,.523,.33),smoothstep(.46,.76,choice));
		crop=mix(crop,vec3(.45,.383,.277),smoothstep(.80,.94,choice));
		vec2 margin=min(fract(strip),1.-fract(strip))*vec2(15.,95.);
		float seam=(1.-smoothstep(.16,.76,min(margin.x,margin.y)))*(1.-smoothstep(.4,2.5,dd));
		soil=mix(crop,vec3(.47,.419,.307),seam*.55);
		soil*=.95+.32*cloud+.16*body+.11*(row-.5)*row_fade+.07*(belt-.5)+.19*g;
	}else if(style<.85){
		// Shallow, silt-fringed water reads as a rill, not a painted cyan stripe.
		float bank=smoothstep(.40,1.01,edge+body*.65);
		float ripple=sin(physical_uv.y*7.3+x*11.+body*3.)*oblique;
		soil=mix(vec3(.276,.346,.298),vec3(.39,.359,.267),bank);
		soil+=vec3(.12*body+.10*cloud+.015*ripple+g*(.045+.22*bank));
		rough=mix(.41,.86,bank);spec=.31;
	}else{
		// Old shoulder paint: dirt and feathered chips expose the substrate.
		float paint=smoothstep(.305+.065*edge,.34+.065*edge,grit.g+coarse.g*.32);
		soil=mix(vec3(.355,.339,.292),vec3(.699,.674,.55),paint)+vec3(.24*g+.19*body+.14*cloud);
	}
	// Only the existing cyan verge strip of the first north-road leg; this
	// is not the transverse authored ditch, a new surface area or a river.
	if(north_verge_finish && p.x>34.45 && p.x<43.5 && p.y>-323.2 && p.y<-281.3 && (style>.79 && style<.81 || style>.415 && style<.425)){
		vec2 t=normalize(vec2(19.60,110.67));
		vec2 rel=p-vec2(31.92,-322.01);
		float z=dot(rel,t);
		float lateral=dot(rel,vec2(t.y,-t.x));
		if(abs(lateral-2.98)<.256 && z>=0.0 && z<37.4){
			float fade=smoothstep(.04,1.04,z)*(1.-smoothstep(26.,37.4,z));
			float stain=clamp(.42+body*.71+cloud*.72+.12*sin(z*1.88+grit.r*.70),0.,1.);
			float end=clamp((.5+g*.67+stone*.27),.08,.92);
			vec3 grains=mix(vec3(.382,.329,.242),vec3(.491,.435,.333),end);
			vec3 silt=mix(vec3(.271,.264,.192),vec3(.402,.344,.235),stain*stain);
			float damp=(1.-smoothstep(.19,.89,edge))*(.64+.30*stain);
			soil=mix(soil,mix(grains,silt,damp),fade);
			rough=mix(rough,.87-.27*damp,fade);
			spec=mix(spec,.12+.06*damp,fade);
		}
	}
	ALBEDO=to_working(clamp(soil,vec3(.025),vec3(.92)));
	ROUGHNESS=rough;SPECULAR=spec;
}
