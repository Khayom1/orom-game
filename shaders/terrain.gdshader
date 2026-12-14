shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D soil_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_roughness : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float texture_scale : hint_range(0.1, 2.0) = 0.54;
uniform float wet_height : hint_range(0.0, 1.0) = 0.28;
uniform float rain_wetness : hint_range(0.0, 1.0) = 0.0;
varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_position.xz;
	vec2 first = p * texture_scale;
	vec2 second = vec2(-p.y, p.x) * texture_scale * 0.731 + vec2(2.17, 7.31);
	float macro = 0.5 + 0.25 * sin(p.x * 0.19 + sin(p.y * 0.13)) + 0.25 * sin(p.y * 0.27 - p.x * 0.11);
	float blend = smoothstep(0.23, 0.77, macro) * 0.64;
	vec3 soil = mix(texture(soil_albedo, first).rgb, texture(soil_albedo, second).rgb, blend);
	float path_center = sin(p.y * 0.22) * 2.0;
	float path_noise = sin(p.y * 1.21 + sin(p.x * 1.7)) * 0.12;
	float path = 1.0 - smoothstep(0.80, 1.65, abs(p.x - path_center) + path_noise);
	float wet = 1.0 - smoothstep(-0.02, wet_height, world_position.y);
	wet = max(wet, rain_wetness * 0.65);
	vec3 dry = soil * mix(vec3(0.65, 0.72, 0.52), vec3(0.91, 0.88, 0.70), macro);
	vec3 worn = mix(soil * vec3(0.80, 0.70, 0.53), vec3(0.24, 0.19, 0.12), 0.20);
	vec3 ground = mix(dry, worn, path * 0.72);
	ALBEDO = ground * mix(1.0, 0.48, wet);
	vec3 n1 = texture(soil_normal, first).rgb;
	vec3 n2 = texture(soil_normal, second).rgb;
	n2.xy = vec2(n2.y, 1.0 - n2.x);
	NORMAL_MAP = mix(n1, n2, blend);
	NORMAL_MAP_DEPTH = mix(0.85, 0.34, path * 0.5 + wet * 0.5);
	ROUGHNESS = mix(0.90 + texture(soil_roughness, first).r * 0.09, 0.52, wet);
	SPECULAR = mix(0.16, 0.35, wet);
}
