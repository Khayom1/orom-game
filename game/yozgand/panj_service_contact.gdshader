shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled, fog_disabled;
// Original under-chassis grounding patch: one reused transparent plane, no
// texture, light, shadow-map, reflection viewport or landscape modification.
void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0);
	float body = (1.0 - smoothstep(.56, 1.0, length(p * vec2(1.01, .99)))) * .27;
	vec2 tire = (p - vec2(.708, .581)) * vec2(5.4, 8.0);
	float contact = (1.0 - smoothstep(.08, 1.0, length(tire))) * .47;
	ALBEDO = vec3(.018, .017, .015);
	ALPHA = max(body, contact);
}
