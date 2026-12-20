uniform bool orom_after_rain_preview = false;

// The preview reuses existing road samples. No extra texture or render pass.
float rain_paving_film(float allowed, float mid, float macro_value, float warp) {
	float field = .505 + .66 * (mid - .5) + .35 * (macro_value - .5) + .17 * (warp - .5);
	float aa = clamp(fwidth(field), .012, .085);
	float damp = smoothstep(.374 - aa, .538 + aa, field);
	float pool = smoothstep(.508 - aa, .645 + aa, field);
	return clamp(allowed, 0., 1.) * (.24 * damp + .76 * pool);
}
