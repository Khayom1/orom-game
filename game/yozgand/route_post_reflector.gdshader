shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://game/yozgand/route_retro.gdshaderinc"
uniform float marker_return_energy : hint_range(0.0, 3.0) = 1.85;
varying float stripe_cover;
varying float model_height;
void vertex() { model_height = VERTEX.y; }
void fragment() {
	// The existing amber plate's 0.67–0.714m model-height interval.
	// Integrating its coverage over the pixel footprint preserves a little
	// return at low resolution if all samples fall in the neighboring black
	// collar. This filters the true stripe area; it does not grow the mesh.
	float py = clamp(0.5 * fwidth(model_height), 0.001, 0.16);
	stripe_cover = clamp((model_height + py - 0.670) / (2.0 * py), 0.0, 1.0)
		- clamp((model_height + py - 0.714) / (2.0 * py), 0.0, 1.0);
	vec3 poster = mix(COLOR.rgb, vec3(0.796, 0.682, 0.463), stripe_cover * (1.0 - COLOR.a));
	ALBEDO = OUTPUT_IS_SRGB ? poster : pow(poster, vec3(2.2));
	ROUGHNESS = mix(1.0, 0.63, stripe_cover);
	SPECULAR = 0.35;
}
void light() {
	float n_l = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float n_v = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 h = normalize(LIGHT + VIEW + vec3(0.00001));
	float l_h = clamp(dot(LIGHT, h), 0.0, 1.0);
	float n_h = clamp(dot(NORMAL, h), 0.0, 1.0);
	vec3 incoming = LIGHT_COLOR * (ATTENUATION / PI);
	DIFFUSE_LIGHT += incoming * route_diffuse_gain(n_l, n_v, l_h, ROUGHNESS);
	SPECULAR_LIGHT += incoming * route_ggx(n_l, n_v, n_h, l_h, ROUGHNESS, 0.0196) * SPECULAR_AMOUNT;
	if (!LIGHT_IS_DIRECTIONAL && stripe_cover > 0.0) {
		float ret = route_return(dot(LIGHT, VIEW), n_l, 0.035, 0.46);
		SPECULAR_LIGHT += incoming * vec3(1.0, 0.62, 0.26) * (stripe_cover * marker_return_energy * ret);
	}
}
