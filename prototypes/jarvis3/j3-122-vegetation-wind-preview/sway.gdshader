shader_type spatial;
// A single opaque surface, with no texture, alpha writes, shadows or wind simulation.
render_mode cull_back, diffuse_lambert, specular_disabled, shadows_disabled;

uniform float phase_cycles : hint_range(0.0, 1.0) = 0.0;
uniform float species_offset_cycles : hint_range(0.0, 1.0) = 0.0;
uniform float amplitude_m : hint_range(0.0, 0.16) = 0.08;
uniform float inverse_height_m : hint_range(0.0, 5.0) = 1.0;

void vertex() {
	// The pinned glTF RGB supplies the paint; RGBA.a is linear bend weight.
	float w = clamp(COLOR.a, 0.0, 1.0);
	float sway = sin(TAU * (phase_cycles + species_offset_cycles)) * clamp(amplitude_m, 0.0, 0.16);
	vec2 direction = vec2(0.8, 0.6);
	VERTEX.xz += direction * (sway * w * w);
	// The same height shear's analytic normal correction (no extra trig).
	float shear = 2.0 * w * sway * clamp(inverse_height_m, 0.0, 5.0);
	NORMAL.y -= shear * dot(direction, NORMAL.xz);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
