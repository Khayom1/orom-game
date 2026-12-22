shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

varying vec3 tint;
varying vec3 local;
varying float finish;

float band(float x, float center, float half_width) {
	float dd = abs(x-center);
	return 1.0 - smoothstep(half_width,half_width+max(fwidth(x),0.003),dd);
}

void vertex() {
	tint = COLOR.rgb;
	local = VERTEX;
	finish = UV2.x;
}

void fragment() {
	vec3 tone = tint;
	float rough = 0.84;
	SPECULAR = 0.22;
	if (finish > 0.5 && finish < 1.5) {
		// Broad matte boards, sanded lighter in the walk lane. Stagger each
		// long joint, and fade fine grain in motion to avoid mobile shimmer.
		vec2 planks = UV*vec2(13.3,2.1);
		float row = floor(planks.x);
		planks.y += fract(row*.418) * .92;
		float long_edge = band(fract(planks.x),.98,.026);
		float end_edge = band(fract(planks.y),.98,.031);
		float grain = sin(UV.x*525.0 + sin(UV.y*34.0 + row*1.61)*1.75)
			* (1.0 - smoothstep(.007,.025,length(fwidth(UV))));
		float wear_lane = (1.0 - smoothstep(.15,.76,UV.x))*.11;
		tone *= (.91 + .095*sin(row*1.61)+.041*grain+wear_lane)
			* (1.0 - max(long_edge*.23,end_edge*.15));
		rough = .91;
	} else if (finish > 1.5 && finish < 2.5) {
		// Quiet indigo cotton blocks and irregular repair line on the elder's
		// bed cover, distinct from the reception area's geometric rugs.
		vec2 q = UV * vec2(4.0,5.0);
		float stitch = max(band(fract(q.x),.96,.026),band(fract(q.y),.96,.025));
		vec2 cell = floor(q);
		float cloth_tone = .97 + .095*sin(dot(cell,vec2(1.83,-1.01)));
		float edge = max(band(UV.x,.075,.018),band(UV.x,.925,.018));
		float detail = sin(UV.x*410.0)*sin(UV.y*350.0)
			* (1.0 - smoothstep(.005,.014,length(fwidth(UV))));
		tone = tint*(cloth_tone + .033*detail) + edge*vec3(.057,.064,.049);
		tone = mix(tone,tone*0.63,stitch*.38);
		rough = .96;
	} else if (finish > 2.5 && finish < 3.5) {
		float grain = sin(UV.x*89.7 + sin(UV.y*17.6)*2.3)
			* (1.0 - smoothstep(.009,.032,length(fwidth(UV))));
		tone *= .94 + .078*grain + .052*sin(UV.x*18.0);
		rough = .70;
	} else if (finish > 3.5 && finish < 4.5) {
		// Worn hand-finished lime surface under the room's own window,
		// never an emissive or day-only lamp.
		float falloff = 1.0 - smoothstep(0.0,1.0,length((local.xz-vec2(-4.2,4.96))*vec2(.51,1.04)));
		float swash = sin(UV.y*33.0+sin(UV.x*13.0)*1.75);
		tone *= .94 + swash*.017 + .16*falloff;
	} else if (finish > 4.5) {
		rough = .54;
		SPECULAR = .32;
	}
	float in_elder = step(local.x,-.94)*step(1.80,local.z);
	vec2 west_yard = (local.xz-vec2(-4.94,3.30))*vec2(1.04,.63);
	vec2 back_yard = (local.xz-vec2(-3.30,4.95))*vec2(.61,1.33);
	float soft = (1.0 - smoothstep(.08,1.0,min(dot(west_yard,west_yard),dot(back_yard,back_yard))))*in_elder;
	ALBEDO = clamp(tone * (vec3(1.0) + soft*vec3(.19,.23,.25)),vec3(0.0),vec3(1.0));
	ROUGHNESS = rough;
}
