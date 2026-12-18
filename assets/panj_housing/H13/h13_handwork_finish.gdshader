shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

varying vec3 pigment;
varying float finish;

float thin_line(float repeat_x, float width) {
	float d = abs(fract(repeat_x)-0.5);
	float aa = max(fwidth(repeat_x),0.005);
	return 1.0 - smoothstep(width,width+aa,d);
}

void vertex() {
	pigment = COLOR.rgb;
	finish = UV2.x;
}

void fragment() {
	vec3 tone = pigment;
	ROUGHNESS = .87;
	SPECULAR = .23;
	if (finish > .5 && finish < 1.5) {
		// Subtle split-grain worktop. Avoid high-frequency alias on the
		// original edge and around children's work materials.
		float grain = sin(UV.y*83.0 + sin(UV.x*14.0 + UV.y*9.0)*1.46);
		grain *= 1.0-smoothstep(.008,.036,fwidth(UV.y));
		float side = 1.0-smoothstep(.01,.17,min(UV.x,1.0-UV.x));
		tone *= .90 + .08*grain + .067*sin(UV.y*12.8) - .06*side;
		ROUGHNESS = .74;
	} else if (finish > 1.5 && finish < 2.5) {
		float threads = sin(UV.x*268.0)*sin(UV.y*192.0);
		threads *= 1.0-smoothstep(.008,.031,length(fwidth(UV)));
		float binding = thin_line(UV.y*2.0,.023);
		float fold = .91 + .10*sin(UV.y*6.283+.5) + .042*threads;
		tone *= fold * (1.0+.09*binding);
		ROUGHNESS = .96;
	} else if (finish > 2.5 && finish < 3.5) {
		float grid = max(thin_line(UV.x*13.0,.013),thin_line(UV.y*10.0,.018));
		tone *= 1.0-.21*grid;
		ROUGHNESS = .93;
	} else if (finish > 3.5 && finish < 4.5) {
		float practice = thin_line(UV.y*5.0,.035);
		tone *= 1.0-.15*practice;
		ROUGHNESS = .94;
	} else if (finish > 4.5) {
		ROUGHNESS = .58;
		SPECULAR = .32;
	}
	// Vertex pigments are stored in linear space. Native GL Compatibility
	// needs the sRGB encoding here; Forward renderers consume linear input.
	vec3 linear_tone = clamp(tone,vec3(0.0),vec3(1.0));
	ALBEDO = OUTPUT_IS_SRGB
		? mix(linear_tone * 12.92,1.055*pow(linear_tone,vec3(1.0/2.4))-.055,step(vec3(.0031308),linear_tone))
		: linear_tone;
}
