shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D palette : source_color, filter_linear_mipmap, repeat_disable;
uniform bool new_details = false;
varying vec3 p_local;
varying vec3 n_local;
varying vec3 tint_vertex;
varying float part;

float h12(vec2 p) {
	vec3 v = fract(vec3(p.xyx) * 0.1031);
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}
float close_detail(vec2 p) {
	vec2 rate = abs(dFdx(p)) + abs(dFdy(p));
	return 1.0 - smoothstep(0.045, 0.19, max(rate.x,rate.y));
}

void vertex() {
	p_local = VERTEX;
	n_local = NORMAL;
	tint_vertex = COLOR.rgb;
	part = UV2.x;
}

void fragment() {
	vec3 p = p_local;
	vec3 n = normalize(n_local);
	float front = clamp(1.0-(abs(p.x+3.12)*0.19 + abs(p.z-5.29)*0.29 + abs(p.y-1.25)*0.13),0.0,1.0);
	float west = clamp(1.0-(abs(p.x+4.91)*0.28 + abs(p.z-2.03)*0.23 + abs(p.y-1.28)*0.13),0.0,1.0);
	float orchard_window = max(front,west) * smoothstep(-0.2,0.8,-p.x);
	float edge_d = min(4.88-abs(p.x), 5.27-abs(p.z));
	// Paint/traffic tones respond to the existing room light. No emission,
	// local point lights, real-time shadows, or additional texture assets.
	ROUGHNESS = 0.84;
	SPECULAR = 0.22;
	if (!new_details) {
		vec3 baked = texture(palette,UV).rgb * tint_vertex;
		float t = floor(UV.x*4.0)+floor(UV.y*4.0)*4.0;
		if (abs(t-5.0)<0.4 && abs(n.y)<0.35) {
			// Existing interior limewash and ceiling keep their atlas & AO.
			// Do not apply to the separate shell, glass, porch or yard.
			vec2 wall = vec2(p.x+p.z,p.y);
			float wave = sin(wall.x*15.4+sin(wall.y*11.2))*.021;
			float trowel = (.96 + wave * close_detail(wall) + .028*sin(wall.x*3.2+wall.y*2.1));
			float old_base = mix(.80,1.,smoothstep(.12,.84,p.y));
			baked *= vec3(1.09,1.01,.91) * trowel * old_base;
		}
		ALBEDO = baked * mix(vec3(.94,.95,.97),vec3(1.14,1.08,1.0),orchard_window);
	} else if (part < 1.5) {
		// Staggered matte wood. Annual rings fade before they can shimmer.
		vec2 q = p.xz;
		float band = floor((q.x+4.88)/.173);
		float z_shift = h12(vec2(band, 17.0))*.94;
		vec2 b = vec2((q.x+4.88)/.173,(q.y+z_shift)/1.84);
		vec2 f = fract(b);
		float aa = max(fwidth(b.x),.012);
		float seam_x = 1.0-smoothstep(.012,.025+aa,min(f.x,1.-f.x));
		float seam_z = (1.0-smoothstep(.004,.012+fwidth(b.y),min(f.y,1.-f.y)));
		float years = sin(f.x*32.0+sin(q.y*3.1+band*.7)*1.55);
		float wood = .92 + .14*h12(vec2(band,floor(b.y))) + years*.045*close_detail(q);
		float entry = 1.0 - smoothstep(.2,2.75,length((q-vec2(0,4.7))*vec2(1.3,1.0)));
		float rim = mix(.78,1.0,smoothstep(.01,.42,edge_d));
		ALBEDO = tint_vertex * wood * (1.0-.17*max(seam_x,seam_z)) * rim * (1.0+entry*.055+orchard_window*.13);
		ROUGHNESS = .89-entry*.09;
	} else {
		vec3 c = tint_vertex;
		if (part < 2.5) {
			vec2 cloth = UV*vec2(22.0,19.0);
			float g = sin(cloth.x*6.283)*sin(cloth.y*6.283)*.043 * (1.-smoothstep(.20,.75,length(fwidth(cloth))));
			c *= .95 + g;
			ROUGHNESS=.96;
		} else if (part < 3.5) {
			ROUGHNESS=.49;
			SPECULAR=.32;
		}
		ALBEDO=c*(.96+orchard_window*.13);
	}
}
