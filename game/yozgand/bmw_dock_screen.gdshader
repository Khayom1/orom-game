shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;
uniform sampler2D atlas : source_color, repeat_disable, filter_linear;
uniform float speed = 0.0;
uniform float bearing = 0.0;
void fragment() {
	// Read a baked clock, compass ring, glyphs, and trim; no viewport, lights or procedural font loop.
	vec2 pix = UV * vec2(192.0, 412.0);
	vec3 color = texture(atlas, pix / vec2(192.0,448.0)).rgb;
	if (pix.y >= 289.0 && pix.y < 332.0 && pix.x >= 49.0 && pix.x < 145.0) {
		float cell = floor((pix.x-49.0)/32.0);
		float divisor = cell < .5 ? 100.0 : (cell < 1.5 ? 10.0 : 1.0);
		float digit = mod(floor(speed/divisor),10.0);
		vec2 glyph = vec2(mod(pix.x-49.0,32.0)/32.0,(pix.y-289.0)/43.0);
		vec4 ink = texture(atlas,(vec2(digit*19.0,416.0) + glyph*vec2(19.0,23.0))/vec2(192.0,448.0));
		if (cell >= 1.5 || speed >= divisor) {color=mix(color,ink.rgb,ink.a);}
	}
	vec2 d = pix-vec2(96.0,172.0);
	vec2 q = mat2(vec2(cos(bearing),-sin(bearing)),vec2(sin(bearing),cos(bearing)))*d;
	// Two-toned directional pointer rotates about the rose in world bearing.
	float arrow = max(max(-30.0-q.y,q.y-17.0),abs(q.x)-(q.y+30.0)*.29);
	float notch = q.y-(8.0+abs(q.x)*.69);
	float dist = max(arrow,notch);
	float aa=max(fwidth(dist),.6);
	color = mix(color, q.x<0.0 ? vec3(.43,.89,.72) : vec3(.12,.65,.52), 1.0-smoothstep(-aa,aa,dist));
	ALBEDO = color;
}
