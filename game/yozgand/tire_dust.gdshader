shader_type spatial;
render_mode cull_disabled, shadows_disabled, specular_disabled;
varying vec4 puff;
void vertex(){
	puff=INSTANCE_CUSTOM;
	float scale_x=length(MODEL_MATRIX[0].xyz);
	float scale_y=length(MODEL_MATRIX[1].xyz);
	MODELVIEW_MATRIX=VIEW_MATRIX*mat4(vec4(INV_VIEW_MATRIX[0].xyz*scale_x,0.),vec4(INV_VIEW_MATRIX[1].xyz*scale_y,0.),INV_VIEW_MATRIX[2],MODEL_MATRIX[3]);
}
void fragment(){
	vec2 p=(UV-0.5)*2.0;
	float ripple=sin(7.3*p.x+2.4*puff.g)*sin(5.2*p.y+6.1*puff.g);
	float fade=1.0-smoothstep(0.12,1.0,length(p)+0.095*ripple);
	ALBEDO=vec3(0.40,0.31,0.22); ROUGHNESS=1.0; ALPHA=puff.r*fade*fade;
}
