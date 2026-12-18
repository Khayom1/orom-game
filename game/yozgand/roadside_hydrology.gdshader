shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D aggregate : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
void fragment(){
	float wet=COLOR.r;
	float fade=COLOR.g;
	vec3 dusty=vec3(.45,.37,.235);
	vec3 verge=vec3(.325,.357,.207);
	vec3 damp=vec3(.223,.216,.159);
	vec3 water=vec3(.177,.227,.195);
	float grass=smoothstep(.12,.25,wet)*(1.-smoothstep(.28,.43,wet));
	float pond=smoothstep(.67,.88,wet)*fade*COLOR.b;
	float grain=.92+texture(aggregate,UV*vec2(.72,.68)).r*.17;
	vec3 soil=mix(dusty,verge,grass*.7);
	soil=mix(soil,damp,smoothstep(.27,.76,wet)*fade*mix(.62,1.,COLOR.b));
	vec3 shade=mix(soil*grain,water*(.94+.06*sin(UV.y*6.7+UV.x*2.6)),pond);
	ALBEDO=OUTPUT_IS_SRGB?shade:pow(shade,vec3(2.2));
	ROUGHNESS=mix(.92,.28,pond);
	SPECULAR=mix(.18,.38,pond);
}
