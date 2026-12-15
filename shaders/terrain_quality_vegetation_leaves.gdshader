shader_type spatial;
render_mode world_vertex_coords, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Original opaque folded leaves: no alpha card, texture, emission or extra pass.
// Parameters retain the rural caller's existing material/wind interface.
uniform vec3 root_color : source_color = vec3(0.12, 0.24, 0.09);
uniform vec3 tip_color : source_color = vec3(0.32, 0.43, 0.17);
uniform float wind_strength : hint_range(0.0, 2.0) = 0.65;
varying float leaf_hue;
varying float leaf_ambient;

void vertex() {
	float flex = clamp(COLOR.r, 0.0, 1.0);
	float size = clamp(COLOR.b, 0.0, 1.0);
	float phase = COLOR.g * 6.2831853;
	float slow = sin(VERTEX.x * 0.47 + VERTEX.z * 0.29 + TIME * 1.31 + phase);
	float flutter = sin(VERTEX.x * 1.83 - VERTEX.z * 1.11 + TIME * 2.13 + phase);
	float wind = (slow * 0.010 + flutter * 0.004) * clamp(wind_strength, 0.0, 2.0);
	float bend = wind * flex * flex * size;
	VERTEX.x += bend;
	VERTEX.z += bend * 0.43;
	VERTEX.y += flutter * 0.0025 * clamp(wind_strength, 0.0, 2.0) * flex * size;
	leaf_hue = COLOR.g;
	leaf_ambient = COLOR.a;
}

void fragment() {
	float edge = abs(UV.x - 0.5) * 2.0;
	float midrib = 1.0 - smoothstep(0.022, 0.065, abs(UV.x - 0.5));
	float veins = 1.0 - smoothstep(0.035, 0.10, abs(fract(UV.y * 6.0 - edge * 1.8) - 0.5));
	vec3 color = mix(root_color, tip_color, clamp(leaf_hue * 0.70 + UV.y * 0.16, 0.0, 1.0));
	color *= 0.93 + midrib * 0.055 + veins * 0.025 - edge * 0.025;
	ALBEDO = color;
	ROUGHNESS = 0.82;
	SPECULAR = 0.18;
	AO = mix(0.78, 1.0, leaf_ambient);
	BACKLIGHT = color * 0.22;
}
