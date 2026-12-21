shader_type spatial;
render_mode cull_disabled,diffuse_burley,specular_schlick_ggx;
// Clothing only. Preserve baked weave, seam value and original folds. Nothing
// here reduces viewport resolution or rewrites skin, eyes, or hands.
uniform sampler2D cloth : source_color,filter_linear_mipmap,repeat_enable;
uniform vec4 surface_color : source_color=vec4(1.);
uniform float roughness_value=.82;
uniform bool has_normal=false;
uniform sampler2D normals : hint_normal,filter_linear_mipmap;
uniform float normal_strength=1.;
uniform bool has_ao=false;
uniform sampler2D occlusion : hint_default_white,filter_linear_mipmap;
uniform vec4 occlusion_channel=vec4(1.,0.,0.,0.);
uniform bool has_rough=false;
uniform sampler2D roughmap : hint_default_white,filter_linear_mipmap;
uniform vec4 rough_channel=vec4(1.,0.,0.,0.);
uniform vec4 actor_style=vec4(0.);
// One original reserved garment tint for an on-duty named Panj clinician or
// desk worker. Other cloth keeps exactly its previous hashed style.
uniform vec4 work_dye : source_color=vec4(0.);
uniform bool individual=false;
uniform float waist=.08;
uniform float shirt_band=.15;
varying vec4 style;
varying float shirt;
varying vec2 local_weave;
vec3 dye(float i) {
	if (i<1.5) return vec3(.20,.43,.55);
	if (i<2.5) return vec3(.73,.72,.62);
	if (i<3.5) return vec3(.35,.46,.37);
	if (i<4.5) return vec3(.40,.30,.37);
	if (i<5.5) return vec3(.32,.39,.51);
	if (i<6.5) return vec3(.64,.44,.32);
	if (i<7.5) return vec3(.56,.63,.66);
	if (i<8.5) return vec3(.49,.38,.37);
	return vec3(.46,.52,.43);
}
void vertex(){
	style=individual?actor_style:INSTANCE_CUSTOM;
	shirt=smoothstep(waist,waist+shirt_band,VERTEX.y);
	local_weave=vec2(VERTEX.x+VERTEX.z*.33,VERTEX.y);
}
void fragment(){
	vec3 original=texture(cloth,UV).rgb*surface_color.rgb;
	float slot=floor(style.r*10.+.5);
	float l=dot(original,vec3(.27,.58,.15));
	vec3 dyed=mix(dye(slot),work_dye.rgb,step(.99,work_dye.a))*pow(max(l,.0001),.70)*1.47;
	// Miniature stripe whose average converges to the base color with distance.
	float lines=local_weave.y*38.+style.b*6.;
	float edge=abs(fract(lines)-.5);
	float aa=max(fwidth(lines),.015);
	float stripe=(1.-smoothstep(.055,.055+aa,edge))*max(0.,1.-aa);
	float check=(step(.56,style.g)*.11)*stripe;
	dyed*=1.-check;
	ALBEDO=mix(original,dyed,shirt*(slot>.0?.86:0.));
	ROUGHNESS=roughness_value*(has_rough?dot(texture(roughmap,UV),rough_channel):1.);
	if(has_normal){NORMAL_MAP=texture(normals,UV).rgb;NORMAL_MAP_DEPTH=normal_strength;}
	if(has_ao){AO=dot(texture(occlusion,UV),occlusion_channel);}
}
