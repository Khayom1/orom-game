shader_type spatial;
render_mode cull_disabled, diffuse_burley;

void fragment() {
	// Dark silt under a shallow film. No planar reflections, transparency,
	// lights or emitters; a restrained glint reuses the district's light.
	float ripples = sin(UV.x * 35. + UV.y * 17. - TIME * 2.4)
		* sin(UV.y * 21. - UV.x * 11. + TIME * 1.7);
	ALBEDO = mix(vec3(.14,.19,.16), vec3(.21,.25,.20), .5 + ripples * .14);
	ROUGHNESS = .43 + ripples * .032;
	SPECULAR = .28;
}
