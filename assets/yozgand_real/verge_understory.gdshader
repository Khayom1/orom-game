shader_type spatial;
render_mode cull_disabled,specular_disabled;
varying vec3 leaf_normal;
varying vec3 pigment;
void vertex(){
	vec3 w=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	float fade=1.-smoothstep(53.,92.,distance(w.xz,CAMERA_POSITION_WORLD.xz));
	VERTEX.y=(VERTEX.y+.04)*fade-.04;
	pigment=COLOR.rgb;
	leaf_normal=normalize(MODELVIEW_NORMAL_MATRIX*NORMAL);
}
void fragment(){
	NORMAL=normalize(leaf_normal);
	ALBEDO=OUTPUT_IS_SRGB?pigment:pow(max(pigment,vec3(.001)),vec3(2.2));
	ROUGHNESS=.91;
}
