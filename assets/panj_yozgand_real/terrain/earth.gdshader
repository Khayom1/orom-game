shader_type spatial;
render_mode diffuse_burley, specular_disabled;
uniform sampler2D macro_image : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D detail_image : hint_default_white, filter_linear_mipmap, repeat_enable;
varying vec2 ground_m;
void vertex() { ground_m = VERTEX.xz; }
void fragment() {
	vec3 rgb = texture(macro_image, UV).rgb;
	// Bright 10 m mixed pixels (metal roofs etc.) are not bright patches of soil.
	// Keep the real broad covariance, bound its contrast around neutral river-valley loam.
	vec3 source_display = OUTPUT_IS_SRGB ? rgb : pow(max(rgb, vec3(0.0)), vec3(1.0 / 2.2));
	vec3 loam = vec3(0.505, 0.440, 0.345);
	vec3 soil = mix(loam, clamp(source_display, loam * 0.74, loam * 1.22), 0.72);
	if (!OUTPUT_IS_SRGB) { soil = pow(soil, vec3(2.2)); }
	float grain = texture(detail_image, ground_m * 0.53).r;
	ALBEDO = soil * mix(0.94, 1.06, grain);
	ROUGHNESS = 0.95;
}
