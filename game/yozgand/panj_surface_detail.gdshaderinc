// Physically tiled, CC0 earth study already shipped in the district.
// Sampling remains continuous across chunks. Derivative fade suppresses
// unresolved micro-contrast and normal sparkle before a mip can shimmer.
#include "res://assets/yozgand_real/materials/normal_frame.gdshaderinc"
uniform sampler2D actual_aggregate : hint_default_white,repeat_enable,filter_linear_mipmap_anisotropic;
vec4 panj_detail_sample(vec2 p){
	vec2 q=vec2(.8*p.x+.6*p.y,-.6*p.x+.8*p.y);
	return mix(texture(actual_aggregate,p*.56),texture(actual_aggregate,q*.62+vec2(.35,.62)),
		.50+.35*sin(p.x*.25+p.y*.34));
}
float panj_detail_coverage(vec2 p){
	return 1.-smoothstep(.075,.47,length(fwidth(p)));
}
