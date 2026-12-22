shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

varying vec3 pigment;
varying float finish;
varying vec3 local_point;

void vertex() {
	pigment = COLOR.rgb;
	finish = UV2.x;
	local_point = VERTEX;
}

float line(float phase, float width) {
	return 1.0 - smoothstep(width, width + max(fwidth(phase), 0.003), abs(fract(phase) - 0.5));
}

void fragment() {
	vec3 tone = pigment;
	float rough = 0.84;
	// One texture-free surface. Large-scale pattern is evaluated from authored UVs;
	// UV derivatives fade out both tile and thread detail before it shimmers.
	if (finish > 0.5 && finish < 1.5) {
		vec2 tile = UV * 2.74;
		tile.x += mod(floor(tile.y), 2.0) * 0.5;
		vec2 cell = floor(tile);
		vec2 seam = fract(tile);
		float mortar = max(line(tile.x + 0.5, 0.019), line(tile.y + 0.5, 0.019));
		float varied = sin(dot(cell, vec2(1.91, -2.48)) + 1.84);
		float grain = sin((UV.x + UV.y * 0.48) * 173.0) * sin(UV.y * 129.4);
		grain *= 1.0 - smoothstep(0.012, 0.034, length(fwidth(UV)));
		tone *= (0.89 + 0.15 * varied + 0.031 * grain) * (1.0 - 0.18 * mortar);
		rough = 0.92;
	} else if (finish > 1.5 && finish < 3.5) {
		bool stair = finish > 2.5;
		vec2 repeat_uv = UV * (stair ? vec2(5.0, 2.5) : vec2(4.0, 4.0));
		vec2 d = abs(fract(repeat_uv) - 0.5);
		float diamond = d.x + d.y;
		float aa = max(fwidth(diamond), 0.013);
		float leaf = 1.0 - smoothstep(0.23 - aa, 0.23 + aa, abs(diamond - 0.22));
		float stitch = 1.0 - smoothstep(0.023, 0.023 + aa, abs(diamond - 0.275));
		float inset = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y));
		float woven_border = smoothstep(0.026,0.039,inset) - smoothstep(0.087,0.105,inset);
		float thread = 0.028 * sin(UV.x * 475.0) * sin(UV.y * 399.0);
		thread *= 1.0 - smoothstep(0.004,0.010,length(fwidth(UV)));
		tone = mix(tone * (0.84 + thread), tone * vec3(1.32,1.19,1.05), leaf * (stair ? 0.29 : 0.61));
		tone += (woven_border * (0.33 + 0.46 * leaf) + stitch * 0.56) * vec3(0.094,0.061,0.032);
		// A small secondary weave and broken warp edging read as cloth from
		// the guest bench, not painted geometric shapes. No light is added.
		vec2 fiber=abs(fract(repeat_uv*3.)-.5);
		float serration=1.-smoothstep(.17,.23+aa,fiber.x+fiber.y);
		float hem_break=sin((UV.x+UV.y*.26)*101.)*.5+.5;
		float weave_near=1.-smoothstep(.014,.068,length(fwidth(repeat_uv)));
		tone*=1.+(.08*serration-.037)*weave_near;
		tone+=vec3(.092,.062,.033)*woven_border*weave_near*hem_break*.54;
		rough = 0.96;
	} else if (finish > 3.5 && finish < 4.5) {
		float wood = sin(UV.y * 93.0 + sin(UV.x * 13.0) * 1.6) * 0.063;
		wood *= 1.0 - smoothstep(0.008,0.032,length(fwidth(UV)));
		tone *= (0.93 + wood + 0.09 * sin(UV.y * 11.0));
		rough = 0.64;
	} else if (finish > 4.5) {
		float tooth = sin(UV.x * 196.0) * sin(UV.y * 241.0);
		tooth *= 1.0 - smoothstep(0.006,0.031,length(fwidth(UV)));
		tone *= 0.96 + 0.026 * tooth;
		rough = 0.91;
	}
	// The reception textiles beyond the window reveal keep a diffuse, cool
	// edge return and a darker central room. Never add a light/emission at night.
	float guest = step(local_point.x,-1.24) * step(local_point.z,-0.73) * step(local_point.y,1.0);
	vec2 from_front = (local_point.xz - vec2(-4.65,-5.70))*vec2(0.44,0.47);
	vec2 from_west = (local_point.xz - vec2(-6.63,-3.0))*vec2(0.45,0.59);
	float return_band = (1.0 - smoothstep(0.03,1.0,min(dot(from_front,from_front),dot(from_west,from_west)))) * guest;
	tone *= vec3(1.0) + vec3(0.23,0.30,0.39) * return_band;
	ALBEDO = clamp(tone, vec3(0.0), vec3(1.0));
	ROUGHNESS = rough;
	SPECULAR = 0.26;
}
