shader_type sky;

float panel(vec3 dir, vec3 face, vec2 extent, float blur) {
	vec3 front = normalize(face);
	vec3 right = normalize(cross(front, vec3(0,1,0)));
	vec3 up = cross(right, front);
	vec2 offset = abs(vec2(dot(dir,right),dot(dir,up))) / max(0.001,dot(dir,front));
	vec2 mask = vec2(1.0)-smoothstep(extent-vec2(blur), extent+vec2(blur), offset);
	return mask.x*mask.y;
}

void sky(){
	vec3 d = EYEDIR;
	vec3 c = mix(vec3(0.18,0.21,0.24),vec3(0.32,0.39,0.51),smoothstep(0.0,1.0,d.y));
	if (AT_CUBEMAP_PASS) {
		c *= 1.0 - 0.80 * smoothstep(-0.2,0.1,d.y) * (1.0 - smoothstep(0.12,0.42,d.y));
		c += vec3(1.4,1.6,2.0)*panel(d,vec3(1.,.65,.25),vec2(.95,.19),.05);
		c += vec3(2.2,2.1,2.0)*panel(d,vec3(-1.,.66,-.24),vec2(1.1,.25),.08);
		c += vec3(1.7)*panel(d,vec3(-.1,1.,.0),vec2(.8,.35),.11);
		c += vec3(1.1,1.14,1.2)*panel(d,vec3(.15,.35,1.),vec2(.65,.13),.06);
	}
	COLOR = c;
}
