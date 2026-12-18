shader_type spatial;
render_mode cull_disabled;
varying vec2 ground_uv;
varying vec2 physical_uv;
varying vec4 tint;
varying float style;
void vertex(){
	ground_uv = VERTEX.xz;
	physical_uv = UV;
	style = UV2.x;
	tint = COLOR;
}
float h(vec2 p){return fract(sin(dot(mod(p,4096.0),vec2(127.1,311.7)))*43758.5453);}
float noise2(vec2 p){
	vec2 f = fract(p); f=f*f*(3.0-2.0*f);
	vec2 g = floor(p);
	return mix(mix(h(g),h(g+vec2(1.,0.)),f.x),mix(h(g+vec2(0.,1.)),h(g+vec2(1.,1.)),f.x),f.y);
}
void fragment(){
	vec2 p = ground_uv;
	float dd = max(fwidth(p.x),fwidth(p.y));
	float broad = noise2(p*.13);
	float med = (noise2(p*1.7)-.5)*(1.-smoothstep(.16,.8,dd));
	float finish = 1.0;
	vec3 substrate = tint.rgb;
	if(style>.55 && style<.75){
		float row_fade=1.-smoothstep(.15,1.0,max(fwidth(physical_uv.x),.001)); 
		float row=.5+.5*cos(physical_uv.x*5.2+.7*sin(physical_uv.y*.032));
		float belt= .5+.5*cos(physical_uv.x*.29+.16*sin(physical_uv.y*.042));
		// Narrow adjoining plots, not an inferred cadastral or crop-species map.
		vec2 strip = vec2(physical_uv.x/15.0, physical_uv.y/95.0);
		float band_id = floor(strip.x);
		strip.y += h(vec2(band_id,5.5))*.78;
		float choice = h(floor(strip));
		vec3 crop = mix(vec3(.68,.78,.53),vec3(.41,.56,.35),smoothstep(.12,.48,choice));
		crop = mix(crop,vec3(.73,.62,.40),smoothstep(.46,.76,choice));
		crop = mix(crop,vec3(.50,.44,.32),smoothstep(.80,.94,choice));
		vec2 margin = min(fract(strip),1.0-fract(strip)) * vec2(15.,95.);
		float edge = clamp(1.-smoothstep(.16,.76,min(margin.x,margin.y)),0.,1.)*(1.-smoothstep(.4,2.5,dd));
		substrate = mix(tint.rgb,crop,.79);
		substrate = mix(substrate,vec3(.51,.48,.34),edge*.58);
		finish=.87 + .19*broad + .15*med + .16*(row-.5)*row_fade + .09*(belt-.5);
	}else if(style>.75 && style<.85){
		finish=.78+.19*broad+.07*sin(physical_uv.y*.57+physical_uv.x*.73)*(.5+.5*broad);
	}else{
		finish=.94+.135*(broad-.5)+.105*med;
		if(style<.32){
			float wheel=smoothstep(.26,.82,abs(abs(physical_uv.x)-.8));
			finish+=.040*(wheel-.5);
		}
	}
	ALBEDO=substrate*finish;
	ROUGHNESS= style>.75 && style<.85 ? .48:.96;
	SPECULAR=style>.75 && style<.85 ? .3:.15;
}
