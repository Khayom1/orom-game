shader_type spatial;
#include "res://game/yozgand/walkway_relief.gdshaderinc"
uniform sampler2D aggregate_tile : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 local_origin;
uniform float length_m;
varying vec2 p;

void vertex() {
	p = VERTEX.xz + local_origin;
}

void fragment() {
	// Shared mipmapped road aggregate, no new texture or alpha-sorted pass.
	vec3 grit = texture(aggregate_tile, p * .54).rgb;
	vec2 rotated = vec2(dot(p,vec2(.85749,.51450)),dot(p,vec2(-.51450,.85749)));
	vec3 coarse = texture(aggregate_tile, rotated * .092 + vec2(.37,.71)).rgb;
	vec3 broad = texture(aggregate_tile, p * .015 + vec2(.51,.11)).rgb;
	float fine = grit.r - .5;
	float wear = coarse.g - .5;
	float field = broad.g - .5;
	float stone = grit.g - .5;
	float edge = abs(UV.x)/.85;
	float bank = smoothstep(.58,1.03,edge+wear*.53);
	float silt = smoothstep(.79,1.02,edge+stone*.24+wear*.25);
	float worn = smoothstep(.56,.68,coarse.g*.8+broad.g*.2+stone*.07);
	// Same compact loess as the unchanged footway at the two side boundaries.
	vec3 soil = mix(vec3(.522,.462,.363),vec3(.634,.548,.418),clamp(.38+field*.36+wear*.9,0.,1.));
	soil = mix(soil,vec3(.441,.384,.292),worn*.54);
	soil += vec3(1.,.91,.78)*(fine*(.44+.37*bank)+.11*wear+.13*field+.09*stone);
	soil = mix(soil,vec3(.477,.414,.312)+vec3(fine*.6+wear*.10),silt*.59);
	// Slightly bleached cast slabs, chipped construction seams, roadward dust.
	// A faint darker repair strip is a game-art feature, not an open drainage channel.
	float dirt = smoothstep(.56,.79,edge+wear*.34+stone*.19);
	float cov = (1.-dirt)*smoothstep(.015,.43,UV.y+wear*.16);
	cov *= 1.-smoothstep(length_m-.15,length_m,UV.y+wear*.045);
	float seam_d = abs(fract((UV.y+.19)/.71+.5)-.5)*.71;
	float aa = max(fwidth(UV.y),.004);
	float close_up = 1.-smoothstep(.037,.20,aa);
	float joints = (1.-smoothstep(.009,.022+aa,seam_d+stone*.015))*close_up;
	float joint_face = (1.-smoothstep(.007,.016+aa,abs(seam_d-.036)))*close_up;
	float repair = (1.-smoothstep(.12,.17+aa,abs(UV.y-.52))) * smoothstep(.53,.84,abs(UV.x)*1.43+stone*.17);
	vec3 slabs = vec3(.557,.552,.511) + vec3(.27*fine+.119*wear+.066*field+.068*stone);
	slabs -= vec3(.18,.16,.13)*joints;
	slabs += vec3(.027,.024,.016)*joint_face;
	slabs = mix(slabs,vec3(.388,.367,.322)+vec3(fine*.22),repair*.52);
	slabs = mix(slabs,soil, smoothstep(.56,.82,coarse.g*.70+broad.g*.3+stone*.15)*.55);
	vec3 finish = mix(soil,slabs,cov);
	// The old edging is small and interrupted, not high-contrast tactile paving.
	// Its outer centimeters blend back into the actual dirt shoulder.
	float bricks = (1.-smoothstep(.036,.079,abs(abs(UV.x)-.676+stone*.017)));
	float ends = smoothstep(.22,.52,UV.y)*(1.-smoothstep(length_m-.13,length_m,UV.y));
	float loss = smoothstep(.26,.38,wear+stone*.53+.23)*.78;
	float course = (1.-smoothstep(.009,.020+aa,abs(fract((UV.y+step(0.,UV.x)*.083)/.181+.5)-.5)*.181)) * close_up;
	vec3 baked = vec3(.546,.412,.319)+vec3(.21*fine+.115*wear+.075*stone);
	baked = mix(baked,vec3(.482,.424,.354)+vec3(.22*fine),course*.74);
	finish = mix(finish,baked,bricks*ends*(1.-loss)*.88);
	vec3 rgb = clamp(finish,vec3(.025),vec3(.92));
	ALBEDO = OUTPUT_IS_SRGB ? rgb : pow(rgb,vec3(2.2));
	// Fine casting irregularities and old chipped slab/brick joints use the
	// same geometric path and existing three grain samples.
	float height=.0045*cov*(1.-joints)+.0018*fine-.002*course*bricks;
	float detail=1.-smoothstep(.035,.19,max(fwidth(p.x),fwidth(p.y)));
	NORMAL=walkway_relief_normal(NORMAL,dFdx(VERTEX),dFdy(VERTEX),dFdx(height),dFdy(height),detail);
	ROUGHNESS = clamp(mix(.98,.89,cov)+fine*.038+joints*.032*cov,.83,.995);
	SPECULAR = .16;
}
