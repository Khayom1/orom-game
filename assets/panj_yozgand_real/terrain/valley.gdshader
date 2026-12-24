shader_type spatial;
render_mode cull_disabled, specular_disabled, blend_mix;
uniform sampler2D valley_color : source_color,filter_linear_mipmap,repeat_disable;
uniform sampler2D native_color : source_color,filter_linear_mipmap,repeat_disable;
uniform sampler2D loam_grain : filter_linear_mipmap,repeat_enable;
uniform sampler2D owned_tiles : filter_nearest,repeat_disable;
varying vec2 world_m;

vec3 display_space(vec3 c){
	return OUTPUT_IS_SRGB ? c : pow(max(c,vec3(0.)),vec3(1./2.2));
}
void vertex(){world_m=VERTEX.xz;}
void fragment(){
	// The route streamer owns these exact square tiles. Never draw over it.
	// All gradients precede spatially divergent discard/branch decisions.
	vec2 regional_uv=world_m/9660.+.5, native_uv=world_m/1920.+.5, grain_uv=world_m*.053;
	vec2 rx=dFdx(regional_uv),ry=dFdy(regional_uv);
	vec2 nx=dFdx(native_uv),ny=dFdy(native_uv);
	vec2 gx=dFdx(grain_uv),gy=dFdy(grain_uv);
	float dist=distance(CAMERA_POSITION_WORLD.xz,world_m);
	float border=max(abs(world_m.x),abs(world_m.y));
	float blend_alpha=(1.-smoothstep(3480.,4890.,dist))*(1.-smoothstep(4250.,4790.,border));
	if(blend_alpha<=0.){discard;}
	vec2 tile=floor(world_m/240.)+20.;
	if(min(tile.x,tile.y)>=0. && max(tile.x,tile.y)<40. &&
			texture(owned_tiles,(tile+.5)/40.).r>.5){discard;}
	vec3 raw=display_space(textureGrad(valley_color,regional_uv,rx,ry).rgb);
	// Preserve shaded parcel colour differences but omit sharply white pixels
	// that correspond to buildings in this low-frequency background texture.
	vec3 exterior=mix(vec3(.503,.456,.356),clamp(raw,vec3(.25,.30,.18),vec3(.69,.65,.49)),.77);
	float edge=border-960.;
	vec3 soil=exterior;
	// The native colour contributes only inside the existing 440 m transition.
	if(edge<440.){
		vec3 local=display_space(textureGrad(native_color,native_uv,nx,ny).rgb);
		vec3 loam=vec3(.505,.440,.345);
		vec3 bank=mix(loam,clamp(local,loam*.74,loam*1.22),.72);
		soil=mix(bank,exterior,smoothstep(0.,440.,edge));
	}
	float grain=textureGrad(loam_grain,grain_uv,gx,gy).r;
	soil*=.96+.08*grain;
	ALBEDO=OUTPUT_IS_SRGB?soil:pow(soil,vec3(2.2));
	// Merge the outer silhouette into the same native sky/fog rather than
	// exposing a rectangular resource boundary or the distant camera clip.
	ALPHA=blend_alpha;
	ROUGHNESS=.95;
}
