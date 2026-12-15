shader_type spatial;
render_mode diffuse_burley;
void fragment() {
	float value = max(COLOR.r,max(COLOR.g,COLOR.b));
	float grey = dot(COLOR.rgb,vec3(0.2126,0.7152,0.0722));
	vec3 muted = mix(COLOR.rgb,vec3(grey),0.28);
	float hoof = smoothstep(0.03,0.055,value)*(1.0-smoothstep(0.12,0.25,value));
	// Authored hoof/dewclaw keratin has a different channel ratio from the
	// mouth/nostril pigment. Keep their dark attachment features unchanged.
	float hoof_response = hoof*smoothstep(0.70,0.78,COLOR.g/max(COLOR.r,0.001));
	vec3 keratin = muted*0.58 + vec3(0.046,0.040,0.033)*hoof;
	// Only the inset iris/pupil carries alpha0.5 on this surface. Attribute
	// alpha is never assigned to ALPHA; both original surfaces stay opaque.
	float eye = 1.0-smoothstep(0.05,0.12,abs(COLOR.a-0.5));
	ALBEDO = mix(keratin,COLOR.rgb*0.48,eye);
	ROUGHNESS = mix(mix(0.80,0.68,hoof_response),0.42,eye);
	SPECULAR = mix(mix(0.14,0.24,hoof_response),0.22,eye);
}
