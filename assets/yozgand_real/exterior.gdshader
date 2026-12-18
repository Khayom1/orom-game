shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Shared exterior material. Tags: corrugate 1, limewash 2, plinth 3, timber 4, pane 5, tin 7, apron 8.
uniform sampler2D surface_relief : filter_linear_mipmap, repeat_enable;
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
		float aa=1.-smoothstep(.14,.48,nx);
		float lines=nearf*(.112*ripple*aa-.067*laps);
		v=.88+lines+.16*patch-.16*smoothstep(.60,.85,soot)*nearf;
		c=mix(c,vec3(.43,.40,.34),.17*smoothstep(.49,.83,patch));
		ROUGHNESS=tin?.59:.95;METALLIC=tin?.23:0.;SPECULAR=tin?.34:.23;
	}else if(tag>1.5 && tag<2.5){
		// Washed lime plaster: broad mineral mottling, a soft capillary tide mark
		// tied to the plinth, weak rain drag under eaves. No colony of dark dots.
		vec2 plane=vec2(world_m.x*.83 + world_m.z*.61, world_m.y);
		vec3 broad=texture(surface_relief,plane*.159).rgb;
		vec3 skim=texture(surface_relief,vec2(UV.x*.74,UV.y*.68)+broad.gb*.12).rgb;
		float tide=.29+(broad.g-.49)*.68;
		float damp=1.-smoothstep(tide-.22,tide+.29,UV.y);
		float eave=1.-smoothstep(0.,.36,abs(UV.y-2.83));
		float rain=texture(surface_relief,vec2(plane.x*.46,plane.y*.077)).g;
		float texture_val=(broad.g-.5)*.145+(skim.r-.5)*.108;
		v=.865+texture_val-.073*damp-.032*eave*(.32+rain)-.029*damp*(skim.b-.2);
		c=mix(c,vec3(.47,.415,.332),damp*.11);
		ROUGHNESS=mix(.94,.86,damp);
	}else if(tag>2.5 && tag<3.5){
		// Dusty plinth and courtyard masonry: irregular offsets and recessed mortar,
		// with derivative coverage to prevent fizzy distant courses.
		vec2 rag=texture(surface_relief,UV*.68).rg-.5;
		vec2 cell=UV*vec2(2.25,4.72)+rag*.053;
		float row=floor(cell.y);cell.x+=.5*mod(row,2.)+.12*(hash21(vec2(row,2.))-.5);
		vec2 edge=.5-abs(fract(cell)-.5);
		float d=min(edge.x*.68,edge.y);
		float f=max(fwidth(UV.y)*3.28,.007);
		float mortar=1.-smoothstep(.010,.025+f,d);
		float stone=hash21(floor(cell));
		vec3 mat=texture(surface_relief,UV*.84+vec2(stone*.32)).rgb;
		c*=.963+.068*(stone-.47)+.094*(mat.g-.47)+.073*(mat.r-.5);
		c=mix(c,c*.79+vec3(.021,.021,.020),mortar*nearf);
		v=1.+.045*sig(abs(edge.y-.039),.008,f)*nearf;
	}else if(tag>3.5 && tag<4.5){
		float streak=grain(vec2(UV.x*16.,UV.y*.58));
		float joints=sig(abs(fract(UV.x*4.75)-.5),.02,fwidth(UV.x)*4.75);
		v=.89+.16*streak-.19*joints*nearf;
	}else if(tag>4.5 && tag<5.5){
		// The light and dark parts belong to the opaque pane: upper sky, a muted
		// horizon, and occasional fabric visible through the glass, no interior mesh.
		float mode=floor((tag-5.)/.07+.5);
		float edge=min(UV.x,1.-UV.x);
		float sky=smoothstep(.09,.95,UV.y);
		float wave=texture(surface_relief,vec2(world_m.x*.039+world_m.z*.047,UV.y*.57)).g;
		float bias=.22+(mode==2.?.036:-.02);
		float drift=bias+(.5+cos(UV.y*3.65))*.044 + .027*wave;
		// Asymmetric side drape or an uncovered pane; the same curtain is not repeated
		// behind every sash. Deliberately low contrast behind reflective glass.
		float cedge=(mode==2. ? UV.x : edge);
		float cloth=(mode==0. || mode==3. ? 0. : 1.)*(1.-smoothstep(drift-.013,drift+.019,cedge));
		float folds=.83+.104*cos(UV.x*93.+.60*sin(UV.y*5.2));
		vec3 glass=mix(vec3(.225,.291,.290),c*vec3(.94,1.04,1.075),sky*.82+.09);
		glass=mix(glass,vec3(.55,.505,.43)*folds,cloth*.66);
		if(mode==3.){
			float lace=(1.-smoothstep(.36,.41,UV.y))*.31;
			glass=mix(glass,vec3(.47,.478,.424),lace);
		}
		float grime=(1.-smoothstep(.0,.16,UV.y))*(.31+.69*wave);
		c=mix(glass,vec3(.405,.408,.34),.14*grime);
		ROUGHNESS=.35+.11*cloth+.09*grime;METALLIC=.06;SPECULAR=.37;
	}else if(tag>7.5){
		float s=grain(world_m.xz*4.5);
		float wheel=grain(vec2(UV.x*5.,UV.y*.32));
		v=.85+.19*wheel+.14*s*nearf;
	}
	c*=v;
	if(!OUTPUT_IS_SRGB){c=mix(c/12.92,pow(max((c+.055)/1.055,vec3(0)),vec3(2.4)),step(vec3(.04045),c));}
	ALBEDO=c;
}
