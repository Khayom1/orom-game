shader_type spatial;
render_mode diffuse_burley, specular_disabled;
uniform sampler2D macro_image : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D detail_image : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D garden_cover : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform sampler2D lane_contact : hint_default_black, filter_linear_mipmap, repeat_disable;
varying vec2 ground_m;
void vertex() { ground_m = VERTEX.xz; }
void fragment() {
	vec3 rgb = texture(macro_image, UV).rgb;
	// Bright 10 m mixed pixels (metal roofs etc.) are not bright patches of soil.
	// Keep the real broad covariance, bound its contrast around neutral river-valley loam.
	vec3 source_display = OUTPUT_IS_SRGB ? rgb : pow(max(rgb, vec3(0.0)), vec3(1.0 / 2.2));
	vec3 loam = vec3(0.505, 0.440, 0.345);
	vec3 soil = mix(loam, clamp(source_display, loam * 0.74, loam * 1.22), 0.72);
	vec2 guv = (ground_m - vec2(-360.0,-505.0)) / 920.0;
	float grass = texture(garden_cover, guv).r;
	// Satellite-derived loam remains underneath; this tint adds the authored garden mosaic.
	grass *= step(0.0,guv.x)*step(0.0,guv.y)*step(guv.x,1.0)*step(guv.y,1.0);
	float spread = texture(detail_image, ground_m * 0.09).r;
	vec3 leaf = mix(vec3(0.335,0.360,0.188),vec3(0.430,0.458,0.282),spread);
	soil = mix(soil, leaf, clamp(grass * 1.42, 0.0, 0.84));
	// One intentionally authored village lane, no z-fighting overlays. R=wall
	// contact, G=worn apron dust, B=untraveled edges. Outside this small tile
	// the original soil, prior landscape composition, and geometry remain exact.
	vec2 lu=(ground_m-vec2(-66.,173.))/vec2(82.,80.);
	if(min(lu.x,lu.y)>0. && max(lu.x,lu.y)<1.){
		vec3 mask=texture(lane_contact,lu).rgb;
		float mid=texture(detail_image,ground_m*.31).r;
		float dust=texture(detail_image,ground_m*2.24).r;
		float comp=smoothstep(.03,.84,mask.g);
		vec3 sweep=mix(vec3(.466,.399,.306),vec3(.567,.478,.363),dust*.62+mid*.38);
		vec3 gravel=mix(vec3(.426,.365,.279),vec3(.572,.540,.430),mid);
		soil=mix(soil,sweep,comp*.62);
		soil=mix(soil,gravel,min(mask.r*.52+mask.b*.18,.59));
		float verde=pow(mask.b,1.37)*smoothstep(.19,.63,mid);
		soil=mix(soil,mix(vec3(.286,.333,.176),vec3(.437,.442,.267),mid),verde*.66);
		soil*=1.-mask.r*(.095+.073*dust);
	}
	if (!OUTPUT_IS_SRGB) { soil = pow(soil, vec3(2.2)); }
	float grain = texture(detail_image, ground_m * 0.53).r;
	ALBEDO = soil * mix(0.94, 1.06, grain);
	ROUGHNESS = 0.95;
}
