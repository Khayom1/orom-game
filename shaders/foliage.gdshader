shader_type spatial;
render_mode world_vertex_coords, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Opaque leaf silhouettes: no texture cards, alpha sorting or grass physics bodies.
uniform vec4 root_color : source_color = vec4(0.28, 0.36, 0.13, 1.0);
uniform vec4 tip_color : source_color = vec4(0.60, 0.55, 0.29, 1.0);
uniform float wind_strength : hint_range(0.0, 2.0) = 0.65;
uniform bool grass_mode = true;
uniform vec3 player_position = vec3(0.0, -1000.0, 0.0);
uniform vec2 walking_direction = vec2(0.0, -1.0);
uniform vec4 trail_0 = vec4(0.0);
uniform vec4 trail_1 = vec4(0.0);
uniform vec4 trail_2 = vec4(0.0);
uniform vec4 trail_3 = vec4(0.0);
uniform vec4 trail_4 = vec4(0.0);
uniform vec4 trail_5 = vec4(0.0);
varying float color_variation;
varying float leaf_height;
varying float ambient_shade;

float trail_field(vec3 at, vec4 point) {
	float horizontal = 1.0 - smoothstep(0.15, 0.85, distance(at.xz, point.xz));
	float vertical = 1.0 - smoothstep(1.0, 2.0, abs(at.y - point.y));
	return horizontal * vertical * point.w;
}

void vertex() {
	vec3 at = VERTEX;
	float flex = COLOR.r;
	leaf_height = UV.y;
	ambient_shade = COLOR.a;
	color_variation = grass_mode ? INSTANCE_CUSTOM.r : COLOR.g;
	float gust = sin(at.x * 0.47 + at.z * 0.29 + TIME * 1.31);
	float ripple = sin(at.x * 1.83 - at.z * 1.11 + TIME * 2.13);
	float wind = (gust * 0.065 + ripple * 0.018) * wind_strength;
	VERTEX.x += wind * flex;
	VERTEX.z += wind * 0.43 * flex;
	if (grass_mode) {
		float current = trail_field(at, vec4(player_position, 1.0));
		float past = max(max(trail_field(at, trail_0), trail_field(at, trail_1)),
			max(max(trail_field(at, trail_2), trail_field(at, trail_3)),
			max(trail_field(at, trail_4), trail_field(at, trail_5))));
		vec2 away = normalize(at.xz - player_position.xz + vec2(0.0001, 0.0002));
		VERTEX.xz += (away * current * 0.30 + walking_direction * past * 0.16) * flex;
		VERTEX.y -= max(current, past * 0.8) * flex * 0.23;
	}
}

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	float spine = 1.0 - smoothstep(0.03, 0.22, abs(UV.x - 0.5));
	vec3 color = mix(root_color.rgb, tip_color.rgb, leaf_height * 0.70 + color_variation * 0.15);
	color *= mix(0.93, 1.12, color_variation);
	color *= 0.94 + spine * 0.09;
	ALBEDO = color;
	EMISSION = color * 0.055;
	ROUGHNESS = 0.88;
	SPECULAR = 0.18;
	AO = mix(0.66, 1.0, ambient_shade);
	// A restrained warm underside remains legible when the sun is behind a leaf.
	BACKLIGHT = color * (grass_mode ? 0.16 : 0.24);
}
