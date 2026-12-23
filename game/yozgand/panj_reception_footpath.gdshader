shader_type spatial;

// The original walk mesh and all of its support remain untouched. Only a
// diffuse limestone finish replaces the bright gravel veil in this one court.
#include "res://assets/yozgand_real/materials/normal_frame.gdshaderinc"
#include "res://game/yozgand/walkway_relief.gdshaderinc"
uniform sampler2D local_mineral : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;

float slab_noise(vec2 p) {
	vec3 q=fract(p.xyx * vec3(.1031,.11369,.13787));
	q+=dot(q,q.yzx+19.19);
	return fract((q.x+q.y)*q.z);
}

void fragment() {
	// Legacy mesh UVs are authored as .58 repeats per metre.
	vec2 m=UV/.58;
	// The original road stays exposed at the very end of the old alpha fade.
	if (m.y>16.82) {discard;}
	float dx=max(fwidth(m.x),fwidth(m.y));
	float detail=1.-smoothstep(.020,.072,dx);
	float z=m.y-7.84;
	vec2 unit=vec2(.461,.334);
	vec2 tile=vec2(m.x+.5*unit.x*mod(floor(z/unit.y),2.),z)/unit;
	vec2 f=fract(tile);
	vec2 seam=min(f,1.-f)*unit;
	float rim=min(seam.x,seam.y);
	float grout=(1.-smoothstep(.005,.017+dx*.55,rim))*detail;
	float chamfer=(1.-smoothstep(.013,.027+dx*.50,rim))*detail;
	float shade=slab_noise(floor(tile));
	vec4 mineral=texture(local_mineral,vec2(m.x*.78+m.y*.29,m.y*.78-m.x*.29));
	float grain=(mineral.r-.50)*detail;
	// The original vertex alpha is still useful as a shoulder weight, not as
	// transparency. Outer slabs read a little paler alongside the old kerb.
	float shoulder=1.-smoothstep(.16,.74,COLOR.a);
	vec3 face=mix(vec3(.517,.478,.414),vec3(.608,.566,.498),shade);
	face=mix(face,vec3(.643,.600,.528),shoulder*.42);
	face+=grain*vec3(.13,.124,.106);
	face*=1.-chamfer*.090;
	face=mix(face,vec3(.402,.368,.313)+grain*.10,grout*.64);
	ALBEDO=OUTPUT_IS_SRGB ? face : pow(max(face,vec3(.01)),vec3(2.2));
	float height=.006*smoothstep(.004,.024,rim+grain*.003)+.0016*grain;
	NORMAL=walkway_relief_normal(NORMAL,dFdx(VERTEX),dFdy(VERTEX),dFdx(height),dFdy(height),detail);
	NORMAL=layered_normal(VERTEX,NORMAL,m,mineral.gb*2.-1.,detail*.34);
	ROUGHNESS=clamp(.91+grout*.047+grain*.050-.02*shade*detail,.83,.98);
	SPECULAR=.13;
}
