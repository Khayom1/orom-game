shader_type spatial;
render_mode cull_disabled,diffuse_burley,specular_schlick_ggx;
varying vec2 spot;
varying vec4 meta;
varying float ceramic;
void vertex(){ spot=UV; meta=COLOR; }
void fragment(){
	// An opaque, weathered paint film or fired enamel, no text image asset.
	float lit=step(.83,meta.a);
	ceramic=smoothstep(.24,.61,meta.a)*(1.-lit);
	float texel=length(vec2(fwidth(spot.x),fwidth(spot.y)));
	float fleck=fract(dot(floor(spot*38.),vec2(.4713,.618)));
	vec3 paint=meta.rgb*(.97+.062*(fleck-.5)*(1.-smoothstep(.036,.18,texel)));
	ALBEDO=OUTPUT_IS_SRGB?paint:pow(max(vec3(.001),paint),vec3(2.2));
	ROUGHNESS=mix(.86,.47,ceramic);
	SPECULAR=.18+ceramic*.14;
	// A pin-scale warm lens, only from the shielded lamp face. No Light3D,
	// glow effect, ambient change, falloff pool or claimed street lighting.
	float lens=1.-smoothstep(.31,.74,length(spot-.5));
	EMISSION=vec3(.46,.169,.023)*lit*lens;
}
void light(){
	float nd=max(dot(NORMAL,LIGHT),0.);
	vec3 e=LIGHT_COLOR*ATTENUATION/3.14159265;
	DIFFUSE_LIGHT+=e*nd;
	// The cream painted outline returns toward the personal torch only.
	if(!LIGHT_IS_DIRECTIONAL && ceramic>.01){
		float ret=smoothstep(.975,.998,dot(LIGHT,VIEW));
		SPECULAR_LIGHT+=e*vec3(.78,.68,.46)*nd*ret*ceramic*.38;
	}
}
