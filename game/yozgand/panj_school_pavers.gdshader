shader_type spatial;
// The only sample is an already-loaded mipmapped district aggregate. All grout
// is measured in metres; fade subpixel joints instead of sharpening against motion.
#include "res://assets/yozgand_real/materials/normal_frame.gdshaderinc"
#include "res://game/yozgand/walkway_relief.gdshaderinc"
uniform sampler2D stone_tile : hint_default_white,repeat_enable,filter_linear_mipmap_anisotropic;
float stone_id(vec2 cell){
	vec3 v=fract(vec3(cell.xyx)*vec3(.1031,.11369,.13787));
	v+=dot(v,v.yzx+19.19);
	return fract((v.x+v.y)*v.z);
}
void fragment(){
	vec2 m=UV; // lateral and forward metres
	float across=abs(m.x);
	float edge=UV2.x-across;
	float z=m.y-6.31;
	vec2 aa=max(fwidth(m),vec2(.0005));
	float px=max(aa.x,aa.y);
	float detail=1.-smoothstep(.013,.065,px);
	vec4 stone=texture(stone_tile,vec2(.72*m.x+.43*m.y,-.43*m.x+.72*m.y));
	float grain=stone.r-.5;
	// Two soldier courses cap the entrance and the roadside end. The long
	// borders protect the edge; the quieter centre is dressed concrete flagstone.
	bool cap=z<.32 || m.y>16.68;
	bool border=edge<.205;
	bool brick=border || cap;
	vec2 unit=brick ? (border ? vec2(.205,.249) : vec2(.246,.32)) : vec2(.53,.358);
	float row=floor((z-.32)/unit.y);
	vec2 p=vec2(m.x+(brick ? 0. : .5*unit.x*mod(row,2.)),z-.32);
	if(border)p=vec2(edge,z);
	vec2 cell=floor(p/unit);
	vec2 phase=fract(p/unit);
	vec2 seam=min(phase,1.-phase)*unit;
	float id=stone_id(cell + vec2(brick?39.:0.,0.));
	float worn=clamp((grain+.06)*2.,0.,.65);
	float groove=min(min(seam.x,seam.y),abs(edge-.205));
	groove=min(groove,min(abs(z-.32),abs(m.y-16.68)));
	float joint=(1.-smoothstep(.001,.010+abs(grain)*.007+px*.35,groove))*detail;
	float bevel=(1.-smoothstep(.009,.023+px*.30,groove))*detail;
	vec3 paving=mix(vec3(.52,.49,.424),vec3(.624,.594,.512),id);
	vec3 clay=mix(vec3(.44,.276,.192),vec3(.585,.381,.257),id);
	float shoulder=smoothstep(.25,0.95,across);
	vec3 diffuse=brick ? clay : paving;
	diffuse+=grain*(brick ? .23 : .21)+shoulder*.018;
	diffuse=mix(diffuse,diffuse*.85,bevel);
	diffuse=mix(diffuse,vec3(.324,.302,.256)+grain*.17,joint*.81);
	diffuse+=vec3(.018,.016,.012)*worn;
	ALBEDO=OUTPUT_IS_SRGB ? diffuse : pow(max(diffuse,vec3(.01)),vec3(2.2));
	// Extrude only the apparent mortar lip: same native walkway triangles.
	float height=.006*smoothstep(.004,.021,groove+grain*.003)+.0015*grain;
	NORMAL=walkway_relief_normal(NORMAL,dFdx(VERTEX),dFdy(VERTEX),dFdx(height),dFdy(height),detail);
	NORMAL=layered_normal(VERTEX,NORMAL,m,stone.gb*2.-1.,(.26+(.18*float(brick)))*detail);
	ROUGHNESS=clamp((brick ? .87 : .91)+grain*.052+joint*.035-worn*.022*detail,.80,.98);
	SPECULAR=.18;
}
