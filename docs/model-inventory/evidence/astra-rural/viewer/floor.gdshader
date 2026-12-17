shader_type spatial;
uniform float wet = 0.0;
varying vec2 xz;

void vertex() {
	xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float contact(vec2 p, vec2 size, float edge) {
	return 1.0 - smoothstep(0.,edge, length(max(abs(p)-size,vec2(0))));
}

void fragment() {
	vec2 p = abs(xz);
	float tire = contact(p-vec2(.74,xz.y<0.?1.266:1.340),vec2(.074,.045),.19);
	float body = contact(p, vec2(.55,1.58), .74);
	float grain = fract(52.982 * fract(dot(xz,vec2(113.15,77.57))));
	vec3 base = vec3(.305,.33,.37) * (1.0-.60*wet);
	ALBEDO = base * (0.995+grain*.01) * (1.0-.58*body) * (1.0-.65*tire);
	ROUGHNESS = .82 - .56*wet;
	SPECULAR = .3*(1.-body);
}
