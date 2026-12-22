shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_schlick_ggx;

uniform sampler2D canopy : source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D bark : source_color,filter_linear_mipmap,repeat_enable;
uniform float wind = .25;
varying vec4 vertex_tint;
varying vec3 family;
varying vec3 local_position;

void vertex() {
	vertex_tint = COLOR;
	family = INSTANCE_CUSTOM.rgb;
	local_position = VERTEX;
	// Roots are fixed. Sway decorrelates across plantings, with individual
	// sprigs responding more strongly than the rigid scaffold.
	float weight=smoothstep(.83,5.8,VERTEX.y);
	float leaf=smoothstep(.1,.4,COLOR.a);
	float gust=sin(TIME*1.22+INSTANCE_CUSTOM.a*6.28)+.34*sin(TIME*2.91+VERTEX.x*.8);
	VERTEX.xz += vec2(gust,cos(TIME*1.7+INSTANCE_CUSTOM.a*6.28)) * wind * weight * (.031+leaf*.033);
}

void fragment() {
	vec3 tint=vertex_tint.rgb;
	if (vertex_tint.a > .75) {
		vec4 sprig=texture(canopy,UV);
		if(sprig.a<.355) { discard; }
		ALBEDO=sprig.rgb*tint*family*1.15;
		ROUGHNESS=.81;
		SPECULAR=.22;
	} else if (vertex_tint.a > .20) {
		float rib=1.-smoothstep(.01,.057,abs(UV.x-.5));
		float half_leaf=.84+UV.y*.19+rib*.11;
		ALBEDO=tint*family*half_leaf;
		ROUGHNESS=.76;
		SPECULAR=.24;
	} else {
		vec3 rough=texture(bark,UV*vec2(2.5,.243)).rgb;
		float seam=sin(UV.x*137.+local_position.y*2.9+sin(UV.x*58.-UV.y*.62)*.91);
		float fissure=smoothstep(.51,.98,seam);
		float base=smoothstep(.0,1.70,local_position.y);
		ALBEDO=tint*(.39+.70*rough)*(1.-fissure*.19)*(.74+base*.28);
		ROUGHNESS=.94;
		SPECULAR=.14;
	}
}

