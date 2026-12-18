shader_type spatial;
render_mode unshaded,blend_add,depth_draw_never,cull_disabled,shadows_disabled,fog_disabled;
uniform vec3 lamp_color : source_color=vec3(1.,.90,.76);
uniform float lamp_strength=.79;
uniform vec3 source_local;
uniform float fade_begin=22.;
uniform float fade_length=6.;
uniform bool distance_fade=true;
varying flat float practical_visibility;
varying vec2 metres;
void vertex(){
	metres=UV;
	// The four vertices must all see the same light-to-camera distance.
	float source_distance=length((MODELVIEW_MATRIX*vec4(source_local,1.)).xyz);
	practical_visibility=distance_fade
		?1.-smoothstep(fade_begin,fade_begin+max(.001,fade_length),source_distance):1.;
}
void fragment(){
	// Geometry is the existing level-paver threshold. UV is measured from
	// the 2.2 m opening toward the ayvon, not from GPS or the outside road.
	float f=metres.x;
	float rim=.94+.158*max(f,0.);
	float across=abs(metres.y-.18*max(f,0.));
	float soft=clamp(fwidth(across)*1.12,.03,.19);
	float edge=1.-smoothstep(rim-.28-soft,rim+soft,across);
	float front=smoothstep(-1.35,-.22,f)*(1.-smoothstep(.37,5.0,f));
	float density=exp(-max(f+.26,0.)*.42);
	float patch=1.+.046*sin(f*5.9+metres.y*6.7);
	ALBEDO=lamp_color*vec3(.34,.30,.263)*lamp_strength;
	ALPHA=clamp(front*edge*density*patch*practical_visibility,0.,.86);
}
