uniform float district_pavement_wetness : hint_range(0.0, 1.0) = 0.0;

// Rain film reuses existing road samples; there is no additional pavement pass.
float rain_paving_film(float allowed, float mid, float macro_value, float warp) {
	float field = .505 + .66 * (mid - .5) + .35 * (macro_value - .5) + .17 * (warp - .5);
	float aa = clamp(fwidth(field), .012, .085);
	float damp = smoothstep(.374 - aa, .538 + aa, field);
	float pool = smoothstep(.508 - aa, .645 + aa, field);
	return district_pavement_wetness * clamp(allowed, 0., 1.) * (.24 * damp + .76 * pool);
}

// Damp grains scatter, but a continuous puddle resolves distinct reflections
// of trees/facades/sky. A roughness floor for distant pixels prevents shimmer.
// Godot dielectric F0 = 0.16 * SPECULAR^2: 0.36 gives ~0.021, appropriate to
// an air/water boundary. It still reflects strongly at grazing angles. No
// extra sample or pass; edge/paint/dry protection remain with the caller.
vec3 rain_paving_optics(float film, float resolved_detail) {
	float continuous=smoothstep(.52,.92,film);
	float rough=mix(.46,mix(.32,.185,clamp(resolved_detail,0.,1.)),continuous);
	float spec=mix(.43,.36,continuous);
	float micro_relief=1.-film*mix(.59,.86,continuous);
	return vec3(rough,spec,micro_relief);
}
