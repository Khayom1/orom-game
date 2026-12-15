shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform float clock_seconds=0.0;
void fragment() {
	float wave=sin(UV.x*8.0+UV.y*4.0-clock_seconds*3.4)*.035+sin(UV.y*12.0-clock_seconds*5.0)*.018;
	ALBEDO=mix(vec3(.075,.17,.16),vec3(.24,.32,.25),smoothstep(-.015,.04,wave));
	NORMAL_MAP=normalize(vec3(wave,.02*cos(UV.y*13.0-clock_seconds*4.0),1.0))*.5+.5;
	ROUGHNESS=.15;SPECULAR=.65;METALLIC=.18;
}
