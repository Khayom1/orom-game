shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_never, diffuse_burley, specular_schlick_ggx, shadows_disabled;

uniform sampler2D original_tint : source_color, filter_linear_mipmap, repeat_enable;
varying flat float glazing_near;
varying flat float camera_inside;
varying vec3 authored_tint;

void vertex() {
	// The pane is a thin box in H18_shell, not a billboard or screenshot.
	// Back-face culling means only one major face tints a given path.
	vec3 eye = inverse(MODELVIEW_MATRIX)[3].xyz;
	glazing_near = 1.0 - smoothstep(21.0, 32.0, length(eye.xz));
	camera_inside =
		(1.0 - smoothstep(6.45,6.90,abs(eye.x)))
		* (1.0 - smoothstep(5.99,6.67,abs(eye.z)))
		* smoothstep(0.04,0.22,eye.y) * (1.0 - smoothstep(6.27,6.42,eye.y));
	authored_tint = COLOR.rgb;
}

void fragment() {
	float glancing = 1.0 - clamp(abs(dot(NORMAL,VIEW)), 0.0, 1.0);
	float fresnel = glancing * glancing * glancing;
	vec3 stock = texture(original_tint, UV).rgb * authored_tint;
	float subtle_wipe = (sin(UV.x * 48.0 + UV.y * 6.5) * 0.004)
		* (1.0 - smoothstep(0.01,0.028,length(fwidth(UV))));
	vec3 close_tint = mix(vec3(0.38,0.45,0.46), vec3(0.19,0.31,0.34), fresnel);
	ALBEDO = mix(stock,close_tint,glazing_near);
	ROUGHNESS = mix(0.25,0.34,glazing_near);
	METALLIC = 0.0;
	SPECULAR = 0.34;
	// Tint the actual scene behind the opening. Fade to the historical tint
	// before the distinct interior mesh starts culling at a distance.
	float clear_alpha = mix(0.25,0.092,camera_inside) + 0.57 * fresnel + subtle_wipe;
	ALPHA = clamp(mix(1.0,clear_alpha,glazing_near),0.0,1.0);
}
