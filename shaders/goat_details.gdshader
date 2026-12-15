shader_type spatial;
render_mode diffuse_burley;
void fragment() {
	float value = max(COLOR.r,max(COLOR.g,COLOR.b));
	float grey = dot(COLOR.rgb,vec3(0.2126,0.7152,0.0722));
	vec3 muted = mix(COLOR.rgb,vec3(grey),0.45);
	float hoof = smoothstep(0.03,0.055,value)*(1.0-smoothstep(0.12,0.25,value));
	ALBEDO = muted*0.58 + vec3(0.038,0.033,0.029)*hoof;
	ROUGHNESS = 0.78;
	SPECULAR = 0.14;
}
