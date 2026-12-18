shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Shared exterior material. Tags: corrugate 1, limewash 2, plinth 3, timber 4, pane 5, tin 7, apron 8.
varying vec3 world_m;
void vertex(){world_m=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
float hash21(vec2 p){
	vec3 v=fract(vec3(p.xyx)*.1031);v+=dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
float grain(vec2 p){
	vec2 i=floor(p), f=fract(p);f=f*f*(3.-2.*f);
	return mix(mix(hash21(i),hash21(i+vec2(1,0)),f.x),mix(hash21(i+vec2(0,1)),hash21(i+vec2(1)),f.x),f.y);
}
float sig(float d,float w,float px){return 1.-smoothstep(w,w+max(px,.001),d);}
void fragment(){
	vec3 c=COLOR.rgb;
	float tag=UV2.x;
	float fp=length(fwidth(UV));
	float nearf=1.-smoothstep(.055,.55,fp);
	float v=1.;
	ROUGHNESS=.89;
	SPECULAR=.29;
	if ((tag>.5 && tag<1.5) || (tag>6.5 && tag<7.5)){
		bool tin=tag>6.5;
		float a=UV.x*(tin?4.47:4.12);
		float nx=max(fwidth(a),.004);
		float ripple=cos(a*6.283185);
		float laps=sig(abs(fract(UV.y/(tin?2.40:1.52))-.49),.010,fwidth(UV.y)/2.5);
		float soot=grain(world_m.xz*1.28);
		float patch=grain(world_m.xz*.34);
		float lines=nearf*(.11*ripple-.085*laps);
		v=.88+lines+.16*patch-.16*smoothstep(.60,.85,soot)*nearf;
		c=mix(c,vec3(.43,.40,.34),.17*smoothstep(.49,.83,patch));
		ROUGHNESS=tin?.59:.95;METALLIC=tin?.23:0.;SPECULAR=tin?.34:.23;
	}else if(tag>1.5 && tag<2.5){
		vec2 envp=vec2(world_m.x*.525+world_m.z*.69,world_m.y);
		float chalk=grain(envp*1.83);
		float cap=(1.-smoothstep(.09,1.4,UV.y))*grain(envp*3.);
		float stain=smoothstep(.51,.88,grain(vec2(envp.x*3.10,envp.y*.25)));
		float chips=smoothstep(.69,.80,grain(envp*8.))*smoothstep(.50,.77,chalk)*nearf;
		float top_eave=smoothstep(2.54,2.89,mod(UV.y,2.97));
		v=.94+.095*chalk-.27*cap-.11*stain-.085*chips-.05*top_eave;
		c=mix(c,vec3(.45,.39,.29),.22*cap+.28*chips);
	}else if(tag>2.5 && tag<3.5){
		vec2 cell=UV*vec2(2.65,5.35);cell.x+=.5*mod(floor(cell.y),2.);
		vec2 seam=abs(fract(cell)-.5);
		float mortar=smoothstep(.424,.495,max(seam.x,seam.y))*nearf;
		float stone=hash21(floor(cell));
		c=mix(c*mix(.80,1.11,stone),vec3(.47,.43,.35),mortar*.69);
	}else if(tag>3.5 && tag<4.5){
		float streak=grain(vec2(UV.x*16.,UV.y*.58));
		float joints=sig(abs(fract(UV.x*4.75)-.5),.02,fwidth(UV.x)*4.75);
		v=.89+.16*streak-.19*joints*nearf;
	}else if(tag>4.5 && tag<5.5){
		ROUGHNESS=.38;METALLIC=.11;SPECULAR=.39;
		v=.89+.11*sin(UV.y*1.37+UV.x*.43);
		c=mix(c,vec3(.22,.25,.25),.19);
	}else if(tag>7.5){
		float s=grain(world_m.xz*4.5);
		float wheel=grain(vec2(UV.x*5.,UV.y*.32));
		v=.85+.19*wheel+.14*s*nearf;
	}
	c*=v;
	if(!OUTPUT_IS_SRGB){c=mix(c/12.92,pow(max((c+.055)/1.055,vec3(0)),vec3(2.4)),step(vec3(.04045),c));}
	ALBEDO=c;
}
