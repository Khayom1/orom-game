// Original CC0 Poly Haven Asphalt 06 and Gravel Ground 01, 2048x2048 (3m repeat).
// R: exposure-normalized measured luminance. GB: original GL normal XY.
// A is raw roughness, not transparency. No source_color conversion on data.
uniform bool road_photo_ready=false;
uniform sampler2D road_asphalt_detail : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D road_gravel_detail : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

// Physical world metres, independent of map chunk/UV origins. Slow deterministic
// warp uses already available macro field; no noise texture or time-dependent crawl.
vec2 road_photo_uv(vec2 metres, float bed, float weather) {
	return vec2(.873*metres.x + .487*metres.y,
		-.487*metres.x + .873*metres.y)/3.0 + vec2(bed,weather)*.13;
}
float road_photo_coverage(vec2 world_dx, vec2 world_dy) {
	// Grain below a pixel footprint ceases to be a resolved detail. Leave
	// the original broad repaired-binder/shoulder/paint masks at ALL distances.
	// Explicit gradients provide stable anisotropic mips at a grazing angle.
	float footprint=max(length(world_dx),length(world_dy));
	return 1.-smoothstep(.085,.34,footprint);
}
vec4 road_photo_sample(vec2 uv, vec2 uv_dx, vec2 uv_dy, float gravel_share) {
	// Only the narrow binder/gravel transition needs both packed maps.
	// The entire paved or loose surface needs a single data fetch (not 3 PBR maps).
	if(gravel_share<=.015)return textureGrad(road_asphalt_detail,uv,uv_dx,uv_dy);
	if(gravel_share>=.985)return textureGrad(road_gravel_detail,uv,uv_dx,uv_dy);
	return mix(textureGrad(road_asphalt_detail,uv,uv_dx,uv_dy),
		textureGrad(road_gravel_detail,uv,uv_dx,uv_dy),gravel_share);
}
vec3 road_photo_colour(vec3 pigment, vec4 data, float gravel_share, float resolved) {
	// Keep the dialect of the original road colour. Photographic chip contrast
	// is stronger in loose shoulder stone than in compact polished binder.
	float grain=(data.r-.5)*mix(.48,.76,gravel_share)*resolved;
	return pigment*(1.+grain);
}
float road_photo_roughness(float rough, vec4 data, float gravel_share, float strength) {
	// The actual 2K asphalt atlas is concentrated at 144..149 / 255.
	// A hard 0.69 minimum flattened all but one of its 4,194,304 texels.
	// Add a soft weathering bias instead: retain measured stone-to-binder
	// ordering and broaden loose gravel, without turning dry paving into water.
	float measured=mix(data.a*.84+.19, data.a*.65+.32, gravel_share);
	return mix(rough,measured,.77*strength);
}
vec3 road_photo_normal(vec3 n, vec3 dx, vec3 dy, vec2 ux, vec2 uy,
		vec4 data, float depth) {
	// Explicit derivatives are captured before material/coverage branching.
	// A repeated real normal map conforms to the rendered terrain triangle,
	// not a new height, collision shape, decal, or extra normal texture.
	vec3 cross_y=cross(dy,n),cross_x=cross(n,dx);
	vec3 tangent=cross_y*ux.x+cross_x*uy.x;
	vec3 bitangent=cross_y*ux.y+cross_x*uy.y;
	float scale=inversesqrt(max(max(dot(tangent,tangent),dot(bitangent,bitangent)),1e-12));
	vec2 slope=(data.gb*2.-1.)*depth;
	return normalize(n+(tangent*slope.x+bitangent*slope.y)*scale);
}
float road_photo_paint_wear(vec4 data, float resolved) {
	// Mineral grains expose a few small chips without interrupting the readable
	// macro stripe or its analytic subpixel coverage/retroreflection.
	return mix(1.,mix(.76,1.,smoothstep(.20,.65,data.r)),resolved*.53);
}
