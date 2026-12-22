// Small lighting terms for passive retroreflective materials, not emissive art.
// Arguments are normalized view-space vectors and the engine light attenuation.
// Intended for OROM's opaque dielectric road/reflectors on desktop and Mobile.
float route_fifth(float x) {
	float a = x * x;
	return a * a * x;
}
float route_diffuse_gain(float nl, float nv, float lh, float rough) {
	float f90 = 2.0 * lh * lh * rough - 0.5;
	return nl * (1.0 + f90 * route_fifth(1.0 - nl)) * (1.0 + f90 * route_fifth(1.0 - nv));
}
float route_ggx(float nl, float nv, float nh, float lh, float rough, float f0) {
	float alpha = rough * rough;
	float a2 = max(alpha * alpha, 0.003);
	float d = nh * nh * (a2 - 1.0) + 1.0;
	float v = 0.5 / max(nl * (nv * (1.0 - alpha) + alpha) + nv * (nl * (1.0 - alpha) + alpha), 0.002);
	float f = f0 + (1.0 - f0) * route_fifth(1.0 - lh);
	return min(nl * a2 * v * f / (d * d), 1.0);
}
float route_return(float alignment, float incidence, float min_inc, float full_inc) {
	// Visual road-scale approximation to a glass bead/prism return lobe.
	// No world-light floor and no light of its own. At oblique incidence it
	// fades according to material type; moving the source off-axis kills it.
	return smoothstep(0.9945, 0.9993, alignment) * smoothstep(min_inc, full_inc, incidence);
}
