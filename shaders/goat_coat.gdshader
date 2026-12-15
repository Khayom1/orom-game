shader_type spatial;
render_mode diffuse_burley;
uniform vec4 coat_color : source_color = vec4(0.72,0.63,0.48,1.0);
uniform vec4 marking_color : source_color = vec4(0.24,0.17,0.11,1.0);
void fragment() {
	// Anatomical pigment and ear lining are authored into the original two
	// surfaces. No runtime hair/noise, texture fetch or transparent surface.
	float marking = clamp(COLOR.r,0.0,1.0);
	float pigment = mix(0.965,1.035,clamp(COLOR.g,0.0,1.0));
	vec3 fur = mix(coat_color.rgb,marking_color.rgb,marking) * 0.62 * pigment;
	// Alpha is a material-region attribute, never opacity. Original assets
	// have alpha1 throughout and retain an ordinary opaque fur response.
	float lining = clamp(1.0-COLOR.a,0.0,1.0);
	vec3 skin = mix(coat_color.rgb,vec3(0.43,0.22,0.17),0.25) * 0.52;
	ALBEDO = mix(fur,skin,lining * 0.72);
	ROUGHNESS = mix(0.94,0.82,lining);
	SPECULAR = mix(0.18,0.22,lining);
}
