// Original OROM foliage deflection. No per-tree script, skinning, colliders or extra pass.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, alpha_to_coverage;

uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 species = vec4(3.232, 10.1, 0.079, 0.91); // woody fork, crown height, maximum tip offset (m), rate
uniform float reach = 50.0;
uniform vec2 wind_world = vec2(0.75, 0.30);
uniform float proof_phase = -1.0; // negative in normal gameplay

void vertex() {
	if (!OUTPUT_IS_SRGB) {
		vec3 low = COLOR.rgb / 12.92;
		vec3 high = pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4));
		COLOR.rgb = mix(low, high, greaterThan(COLOR.rgb, vec3(0.04045)));
	}
	vec2 center = MODEL_MATRIX[3].xz;
	vec2 to_eye = MAIN_CAM_INV_VIEW_MATRIX[3].xz - center;
	float range_weight = 1.0 - smoothstep(reach * reach * 0.56, reach * reach, dot(to_eye,to_eye));
	float bend = smoothstep(species.x, species.y, VERTEX.y) * range_weight * species.z;
	if (bend > 0.0) {
		float t = proof_phase < 0.0 ? TIME : proof_phase;
		float phase = dot(center, vec2(0.21, 0.13));
		float broad = sin(t * species.w * 1.51 + phase);
		float whisper = sin(t * (3.02 + species.w) + phase * 1.31 + dot(VERTEX.xz, vec2(.67,.49)));
		vec3 wind = vec3(wind_world.x,0.0,wind_world.y) * (bend * (0.74 * broad + 0.26 * whisper));
		vec2 xz = vec2(dot(MODEL_MATRIX[0].xyz,wind)/max(dot(MODEL_MATRIX[0].xyz,MODEL_MATRIX[0].xyz),0.001),
			dot(MODEL_MATRIX[2].xyz,wind)/max(dot(MODEL_MATRIX[2].xyz,MODEL_MATRIX[2].xyz),0.001));
		VERTEX.xz += xz;
	}
}

void fragment() {
	vec4 tex = texture(atlas,UV) * COLOR;
	ALBEDO = tex.rgb;
	ROUGHNESS = 0.96;
	SPECULAR = 0.5;
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = 0.27;
	ALPHA_ANTIALIASING_EDGE = 0.17;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(atlas,0));
}
