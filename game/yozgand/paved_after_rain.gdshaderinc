uniform float district_pavement_wetness : hint_range(0.0, 1.0) = 0.0;

// Rain film reuses existing road samples; there is no additional pavement pass.
float rain_paving_film(float allowed, float mid, float macro_value, float warp) {
	float field = .505 + .66 * (mid - .5) + .35 * (macro_value - .5) + .17 * (warp - .5);
	float aa = clamp(fwidth(field), .012, .085);
	float damp = smoothstep(.374 - aa, .538 + aa, field);
	float pool = smoothstep(.508 - aa, .645 + aa, field);
	return district_pavement_wetness * clamp(allowed, 0., 1.) * (.24 * damp + .76 * pool);
}

// The same opaque dielectric film broadens its highlight when the existing
// pavement detail becomes unresolved. No new texture, reflection pass, light
// or world lookup. Returned z scales only micro normals, not the visible grain.
vec3 rain_paving_optics(float film, float resolved_detail) {
	vec3 wet = vec3(
		mix(.44, .30, resolved_detail),
		mix(.56, .53, resolved_detail),
		1.0 - .71 * film
	);
	return wet;
}
