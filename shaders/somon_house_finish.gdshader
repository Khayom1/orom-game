shader_type spatial;
render_mode diffuse_burley;
varying vec3 at;
varying vec3 axis;
uniform int finish_kind=0;
void vertex(){at=VERTEX;axis=NORMAL;}
float cell(vec2 a){return fract(dot(mod(a,vec2(17.,23.)),vec2(.317,.719)));}
float fade(float a,float b,float q){return 1.-smoothstep(a,b,q);}
float runoff(float x,float y,float anchor,float width,float peak){
	float bent=abs(x-anchor-(y-.35)*.079);
	return fade(width*.26,width,bent)*fade(.07,.39,abs(y-peak));
}
void fragment(){
	float floor_plane=step(.72,abs(axis.y));
	vec2 w=abs(axis.x)>.60?at.zy:at.xy;
	vec2 p=mix(w,at.xz,floor_plane);
	vec2 area=floor(p*1.87);
	vec2 f=smoothstep(vec2(0.),vec2(1.),fract(p*1.87));
	float salt=mix(mix(cell(area),cell(area+vec2(1.,0.)),f.x),mix(cell(area+vec2(0.,1.)),cell(area+vec2(1.,1.)),f.x),f.y);
	if(finish_kind==0){
		float front=fade(.041,.14,abs(at.z+5.30));
		float foot=fade(.076,.48,at.y+(salt-.46)*.14);
		float plinth=fade(.18,.385,at.y+salt*.042);
		float water=runoff(at.x,at.y,-.94,.103,.64)+runoff(at.x,at.y,1.04,.123,.62)+runoff(at.x,at.y,2.85,.13,.60)+runoff(at.x,at.y,4.59,.148,.56);
		float sill=fade(.035,.248,abs(at.y-.792))*max(fade(.95,1.24,abs(at.x)),fade(.83,1.10,abs(at.x-3.75)));
		float reveal=fade(.032,.16,abs(abs(at.x)-1.097))*fade(.51,.73,abs(at.y-1.55));
		reveal=max(reveal,fade(.028,.14,abs(abs(at.x-3.75)-.941))*fade(.51,.73,abs(at.y-1.55)));
		float door=fade(.046,.217,abs(abs(at.x+3.6)-.848))*fade(.94,1.24,abs(at.y-1.12));
		float gutter=runoff(at.x,at.y,5.74,.233,.69)*.5;
		float soffit=smoothstep(2.71,2.91,at.y)*(.74+.26*salt);
		vec3 lime=mix(vec3(.49,.428,.333),vec3(.609,.560,.459),.44+.56*salt);
		vec3 brush=mix(vec3(.340,.283,.216),vec3(.434,.365,.285),salt*.65);
		lime=mix(lime,brush,.51*plinth);
		lime*=1.-foot*.115-soffit*.084-front*(.102*water+.137*sill+.166*reveal+.123*door+.104*gutter);
		float lintel=fade(.021,.183,abs(at.y-2.219))*max(fade(1.0,1.31,abs(at.x)),fade(.86,1.18,abs(at.x-3.75)));
		float fine_mask=(1.-smoothstep(.018,.078,max(fwidth(w.x),fwidth(w.y))));
		float fleck=(cell(floor(w*vec2(45.,38.)))-.41)*fine_mask;
		float hand=front*clamp(.63*sill+.75*reveal+.62*door+.56*lintel+.37*water+.33*foot,0.,1.);
		// Restrict chipped aggregate and subtle exposed brick tint to damp
		// repaired material immediately adjacent to the actual openings.
		vec3 worn_lime=mix(vec3(.372,.307,.229),vec3(.566,.487,.371),.58+.38*salt);
		lime=mix(lime,worn_lime,hand*(.19+.083*fleck));
		ALBEDO=lime*(1.+fleck*hand*.139);ROUGHNESS=.91+.035*hand;SPECULAR=.13;
	}else{
		vec2 t=p/(finish_kind==2?vec2(.428,.324):vec2(.474,.361));
		t.x+=.5*mod(floor(t.y),2.);
		vec2 s=.5-abs(fract(t)-.5);
		float px=clamp(max(fwidth(p.x),fwidth(p.y)),.003,.038);
		float joint=fade(.007,.031+px,min(s.x,s.y));
		float grit=cell(floor(t));
		vec3 limestone=mix(vec3(.384,.342,.270),vec3(.502,.458,.365),.67*grit+.31*salt);
		if (finish_kind==2) limestone=mix(limestone,vec3(.392,.354,.281),.56);
		float softfoot=fade(.06,.545,abs(at.z+5.28))*fade(5.85,6.2,abs(at.x));
		float posts=fade(.122,.365,abs(abs(at.x)-5.8))*fade(.10,.39,min(abs(at.z+7.10),abs(at.z+5.25)));
		limestone*=(1.-.14*joint)*(1.-.17*softfoot-.20*posts);
		vec3 cut=mix(vec3(.309,.265,.198),vec3(.469,.414,.322),.27+.65*salt);
		ALBEDO=mix(cut,limestone,floor_plane);
		ROUGHNESS=.91;SPECULAR=.14;
	}
}

