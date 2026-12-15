shader_type spatial;
render_mode diffuse_burley;
uniform vec4 coat_color : source_color = vec4(0.72,0.63,0.48,1.0);
uniform vec4 marking_color : source_color = vec4(0.24,0.17,0.11,1.0);
void fragment() {
	// Retain diffuse headroom under the shipped bright mobile day lighting.
	ALBEDO = mix(coat_color.rgb,marking_color.rgb,COLOR.r) * 0.62;
	ROUGHNESS = 0.94;
	SPECULAR = 0.18;
}
