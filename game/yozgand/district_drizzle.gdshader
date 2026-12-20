shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 rain_anchor;
uniform float rain_clock = 0.0;
uniform float rain_strength = 0.0;
uniform vec2 rain_drift;
uniform float rain_light = 1.0;
uniform float near_fade = 1.35;
varying float drop_opacity;

void vertex() {
	vec3 seed = INSTANCE_CUSTOM.xyz;
	vec3 box = vec3(16.0, 10.0, 16.0);
	float fall = rain_clock * mix(6.1, 9.0, seed.y);
	vec3 drift = vec3(rain_drift.x, -1.0, rain_drift.y);
	vec3 offset = mod(seed * box + drift * fall - rain_anchor + box * .5, box) - box * .5;
	float fade_edge = 1.0 - smoothstep(5.8, 7.8, length(offset.xz));
	float fade_vertical = 1.0 - smoothstep(3.5, 4.85, abs(offset.y));
	drop_opacity = fade_edge * fade_vertical * smoothstep(near_fade, near_fade + 1.5, length(offset));
	float len = mix(.085, .205, INSTANCE_CUSTOM.w);
	VERTEX = offset - drift * VERTEX.y * len + INV_VIEW_MATRIX[0].xyz * VERTEX.x * .012;
}

void fragment() {
	ALBEDO = mix(vec3(.25, .34, .42), vec3(.62, .71, .76), rain_light);
	ALPHA = (1.0 - abs(UV.y * 2.0 - 1.0)) * drop_opacity * rain_strength * mix(.12, .34, rain_light);
}
