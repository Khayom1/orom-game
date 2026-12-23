shader_type spatial;
render_mode cull_disabled,diffuse_burley,specular_schlick_ggx;
// Keep source fibre/coverage and preserve roots. Crown and part silhouettes
// diverge subtly among fictional wardrobe profiles; never age/ethnicity inference.
uniform sampler2D fibres : source_color,filter_linear_mipmap,repeat_enable;
uniform vec4 surface_color : source_color=vec4(1.);
uniform float roughness_value=.86;
uniform bool has_rough=false;
uniform sampler2D roughmap : hint_default_white,filter_linear_mipmap;
uniform vec4 rough_channel=vec4(1.,0.,0.,0.);
uniform float alpha_cut=.42;
uniform vec4 actor_style=vec4(0.);
uniform bool individual=false;
uniform float crown_y=.78;
varying vec4 style;
void vertex(){
	style=individual?actor_style:INSTANCE_CUSTOM;
	float enabled=step(.05,style.r);
	float mask=smoothstep(crown_y-.14,crown_y-.012,VERTEX.y)*enabled;
	float height=(style.b-.45)*.046;
	VERTEX.y+=mask*height;
	VERTEX.x+=mask*(.009*(style.g-.5)+VERTEX.x*(style.g-.5)*.16);
	VERTEX.z+=mask*(style.a-.50)*.015;
}
void fragment(){
	vec4 c=texture(fibres,UV)*surface_color;
	vec3 warm=mix(vec3(.86,.89,.94),vec3(1.17,.99,.85),style.a);
	ALBEDO=c.rgb*mix(vec3(1.),warm,step(.05,style.r));
	// Preserve the gloss variations actually painted into the near hair
	// (raw data, not sRGB). Do not sample a dummy map for other hairstyles.
	float rough=roughness_value;
	if(has_rough){rough*=dot(texture(roughmap,UV),rough_channel);}
	ROUGHNESS=clamp(rough+(style.g-.5)*.08,has_rough?.10:.56,has_rough?1.:.94);
	ALPHA=c.a;ALPHA_SCISSOR_THRESHOLD=alpha_cut;
}
