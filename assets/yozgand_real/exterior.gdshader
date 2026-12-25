shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://assets/yozgand_real/materials/normal_frame.gdshaderinc"
uniform sampler2D sash_color_rough : hint_default_white,filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D sash_normal_ao_metal : hint_default_white,filter_linear_mipmap_anisotropic,repeat_disable;
// Bound only by the actual district shell kit (including West/Panj streamed copies).
uniform bool fitted_roof_skin = false;
// Default finished pass; switch only for matched independent review.
uniform bool architecture_filter_v2 = true;
uniform sampler2D roof_sheet : hint_default_white,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D gable_board : hint_default_white,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D plaster_study : hint_default_white,filter_linear_mipmap_anisotropic,repeat_enable;
// Shared exterior material. Tags: corrugate 1, limewash 2, plinth 3, timber 4, pane 5, tin 7, apron 8.
uniform sampler2D surface_relief : filter_linear_mipmap, repeat_enable;
uniform bool sky_shelter_day = false;
// Explicit opt-in per Panj material; original Yozgand/Dehbaland shading unaffected.
// Reuse established relief samples, metric UVs and derivative anti-aliasing.
uniform bool panj_architecture_pbr = false;
// Opt-in on the mapped Panj quarter only. Same meshes/texture sample count;
// different surface response using the existing source-packed mineral study.
uniform bool panj_surface_finish = false;
// Fractional obstruction falls with separation instead of painting a
// metal roof-shadow stripe onto every wall. Unitless, no lookup or ray.
float near_shelf(float separation,float reach) {
	float d=max(0.,separation);
	return 1.-d*inversesqrt(d*d+reach*reach);
}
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
	if(tag>23.9 && tag<24.1){
		// Actual source aluminium/paint atlas: RGB + measured roughness,
		// tangent-space GL normal XY + unused ARM R + metallic.
		vec4 source=texture(sash_color_rough,UV);
		vec4 detail=texture(sash_normal_ao_metal,UV);
		float source_luma=dot(source.rgb,vec3(.299,.587,.114));
		// Keep established regional paint families, retaining the source
		// finish, material contrast and unpainted hardware response.
		c=mix(c*clamp(source_luma/.23,.76,1.24),source.rgb,.16+.5*detail.a);
		NORMAL=layered_normal(VERTEX,NORMAL,UV,detail.rg*2.-1.,.70);
		ROUGHNESS=clamp(source.a,.20,.94);METALLIC=detail.a;
		AO=1.;SPECULAR=.36; // Original glTF has no occlusionTexture.
	}else if(tag>19.9 && tag<20.4){
		// New actual raised plaster profiles and wall-mounted exterior fixtures.
		vec3 stucco=texture(surface_relief,UV*vec2(3.9,2.60)).rgb;
		float tiny=1.-smoothstep(.026,.24,fp);
		v=.96+(.20*(stucco.r-.48)+.11*(stucco.g-.5))*tiny;
		ROUGHNESS=.94;SPECULAR=.22;
		if(tag>20.1){ROUGHNESS=mix(.42,.79,stucco.g);METALLIC=.14;SPECULAR=.31;}
	}else if ((tag>.5 && tag<1.5) || (tag>6.5 && tag<7.5)){
		bool tin=tag>6.5;
		vec3 sunward=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
		// Real pitches only; horizontal flashings keep their authored non-sheet finish.
		float tilt=length(sunward.xz);
		if(fitted_roof_skin && sunward.y>.55 && tilt>.075){
			// Orthogonal frames in true metres on EACH facet. Hip-end sheets now
			// follow gravity towards their own eave instead of running along it.
			vec3 course=vec3(-sunward.z,0.,sunward.x)/tilt;
			vec3 down=cross(sunward,course);
			vec2 sheet_m=vec2(dot(world_m,course),dot(world_m,down));
			vec2 sheet_uv=sheet_m/1.12;
			vec4 src=texture(roof_sheet,sheet_uv);
			vec2 deriv=fwidth(sheet_m);
			float rib_fade=1.-smoothstep(.017,.057,max(deriv.x,deriv.y*.24));
			vec2 slope=(src.rg*2.-1.)*(tin?.93:.63)*rib_fade;
			NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*(course*slope.x+down*slope.y));
			float luma=clamp(src.b/.688,.54,1.30);
			// Select stock sheet families; never turn matte fibre-cement into shiny steel.
			float panel_u=sheet_m.x/1.045;
			float panel_v=sheet_m.y/2.10+floor(panel_u)*.018;
			float joint_u=sig(abs(fract(panel_u+.5)-.5),.003,deriv.x/1.045);
			float joint_v=sig(abs(fract(panel_v+.5)-.5),.005,deriv.y/2.10);
			float seams=max(joint_u,joint_v)*(1.-smoothstep(.014,.10,length(deriv)));
			float wear=smoothstep(.67,.92,src.a);
			// Real sheet widths, not screen noise: adjacent production batches
			// and an occasional replaced panel age differently. Edges coincide
			// with actual panel laps; average away only beyond pixel resolution.
			vec2 sheet_id=floor(vec2(panel_u,panel_v));
			float batch=hash21(vec2(sheet_id.x,0.));
			float patch=hash21(sheet_id+vec2(.12,19.6));
			float repair=smoothstep(.89,.99,patch);
			float panel_read=1.-smoothstep(.085,.45,max(deriv.x,deriv.y*.49));
			float panel_tone=(batch-.5)*.085+(patch-.5)*.082+repair*.092;
			c=mix(c,c*vec3(.93,.90,.86),tin?wear*.50:wear*.28);
			c*=mix(vec3(1.),vec3(1.025,1.005,.975),panel_read*(1.-batch)*wear);
			v=mix(.97,luma,tin?.89:.70)*(1.-seams*.19)*(1.+panel_read*panel_tone);

			ROUGHNESS=tin?clamp(src.a*.76+.06,.37,.89):clamp(.79+src.a*.15,.81,.96);
			METALLIC=tin?mix(.46,.18,wear):0.;
			SPECULAR=tin?.41:.24;
		}else{
		float a=UV.x*(tin?4.47:4.12);
		float nx=max(fwidth(a),.004);
		// The mesh has metric UVs but no tangent attribute. Its U surface gradient
		// gives a corrugation direction even on clipped hips or rotated awnings.
		vec3 du=cross(dFdy(VERTEX),NORMAL)*dFdx(UV.x)
			+cross(NORMAL,dFdx(VERTEX))*dFdy(UV.x);
		float orient=sign(dot(dFdx(VERTEX),cross(dFdy(VERTEX),NORMAL)));
		vec3 across=du*(orient*inversesqrt(max(dot(du,du),1e-12)));
		float resolvable=nearf*(1.-smoothstep(.14,.46,nx));
		float rib=sin(a*6.283185);
		NORMAL=normalize(NORMAL+across*(rib*resolvable*(panj_surface_finish?(tin?.54:.38):(tin?.37:.25))));

		// A single filtered sample replaces eight procedural corner hashes.
		// Rolled tin carries a soft lap and dust; cement has no metallic glint.
		vec3 patina=texture(surface_relief,UV*vec2(.21,.075)).rgb;
		float dust=smoothstep(.38,.70,patina.g);
		float weathered=smoothstep(.48,.73,patina.b)*dust;
		float panel=UV.y/(tin?2.40:1.52);
		float laps=sig(abs(fract(panel)-.49),.010,fwidth(panel));
		float lap_resolved=1.-smoothstep(.07,.27,fwidth(panel));
		v=.94+.10*(patina.r-.5)-.095*weathered-.083*laps*lap_resolved;
		c=mix(c,vec3(.50,.44,.35),(tin?.13:.18)*dust);
		ROUGHNESS=tin?mix(.45,.76,dust):.94;
		METALLIC=tin?mix(.26,.10,dust):0.;SPECULAR=tin?.35:.22;
		if(panj_architecture_pbr){
			// Fastener heads on the original corrugated sheet laps, in real metres.
			// The filter interval removes only subpixel aliasing, not distant roofs.
			vec2 fast=vec2((fract(a+.5)-.5)/4.12,
				(fract(UV.y/(tin?1.20:.94)+.5)-.5)*(tin?1.20:.94));
			float px=max(fwidth(UV.x),fwidth(UV.y));
			float resolved=(1.-smoothstep(.009,.034,px))*nearf;
			float head=1.-smoothstep(.009,.016+px,length(fast));
			float ring=sig(abs(length(fast)-.017),.004,px);
			v+=resolved*(head*(tin?.13:.08)-ring*.035);
			float exposed=smoothstep(.68,.84,patina.r)*(1.-dust)*resolved;
			ROUGHNESS=tin?mix(.35,.79,dust):mix(.82,.96,dust);
			METALLIC=tin?mix(.08,.42,exposed):0.;
			SPECULAR=tin?.39:.27;
			if(panj_surface_finish){
				// Sheet courses of real corrugated cement and painted galvanized tin.
				// Age clustering comes from the already sampled patina, not noise
				// evaluated per pixel or an extra roof decal.
				float lived=smoothstep(.39,.69,patina.r)*(.38+.62*dust);
				float seam=sig(abs(fract(panel)-.49),.022,fwidth(panel))*lap_resolved;
				float oxide=lived*(tin?.26:.12);
				vec3 aged=tin?vec3(.39,.31,.25):vec3(.43,.43,.35);
				float lum=dot(c,vec3(.299,.587,.114));
				c=mix(vec3(lum),c,1.28);
				c=mix(c*.91,aged,oxide);
				v+=.17*(patina.r-.5)-.12*seam-.04*lived;
				ROUGHNESS=tin?mix(.34,.81,lived):mix(.75,.96,lived);
				METALLIC=tin?mix(.19,.41,exposed):0.;
			}
		}
		}
	}else if(fitted_roof_skin && tag>2.30 && tag<2.36){
		// Original gable infill polygons above the eave, not the habitable wall.
		// Weathered and locally painted timber rather than the raw orange source.
		vec3 wn=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
		vec2 horizontal=normalize(vec2(-wn.z,wn.x)+vec2(.00001));
		vec2 local=vec2(dot(world_m.xz,horizontal),world_m.y);
		float grain_l=texture(gable_board,local*vec2(.82,.41)).r;
		float board=clamp(grain_l/.429,.48,1.38);
		float faded=clamp((grain_l-.26)*1.5,0.,.78);
		vec3 painted=mix(c*vec3(.82,.77,.68),vec3(.50,.49,.44),.24);
		c=mix(painted*board,painted*(.79+.39*faded),.26);
		ROUGHNESS=.88;SPECULAR=.25;
	}else if(tag>1.5 && tag<2.5){
		// Washed lime plaster: broad mineral mottling, a soft capillary tide mark
		// tied to the plinth, weak rain drag under eaves. No colony of dark dots.
		vec2 plane=vec2(world_m.x*.83 + world_m.z*.61, world_m.y);
		vec3 broad=texture(surface_relief,plane*.159).rgb;
		vec3 skim=texture(surface_relief,vec2(UV.x*.74,UV.y*.68)+broad.gb*.12).rgb;
		float tide=.29+(broad.g-.49)*.68;
		float damp=1.-smoothstep(tide-.22,tide+.29,UV.y);
		float gable=step(2.29,tag);
		float rear=step(2.04,tag)*(1.-gable);
		float shelter=1.-smoothstep(.028,.42,min(abs(UV.y-2.92),abs(UV.y-5.84)));
		float eave=(1.-gable)*shelter;
		float rain=texture(surface_relief,vec2(plane.x*.46,plane.y*.077)).g;
		float texture_val=(broad.g-.5)*.145+(skim.r-.5)*.108;
		float streak=rear*smoothstep(.49,.67,rain)*damp;
		v=.865+texture_val-.073*damp-eave*(.036+.060*rear)*(.62+.38*rain)-.029*damp*(skim.b-.2)-.031*streak;
		c=mix(c,vec3(.47,.415,.332),damp*(.11+.052*rear));
		ROUGHNESS=mix(.94,.86,damp);
		if(UV2.y>.5){
			// A low band is a plausible washable lime/plaster finish, not a vinyl stripe.
			// Band changes follow the building profile and moisture softens the lower edge.
			float cool=step(.5,1.-abs(UV2.y-2.));
			float plain=step(2.5,UV2.y);
			float girt=mix(.65,.91,cool)+.09*plain;
			float chipped=texture(surface_relief,vec2(plane.x*2.65,UV.y*6.1)).r;
			float edge_y=girt+(skim.g-.51)*.067+(chipped-.54)*.034;
			float antialias=max(fwidth(UV.y)*.68,.008);
			float band=(1.-smoothstep(edge_y-antialias,edge_y+antialias,UV.y))*(1.-gable);
			vec3 top=mix(vec3(.805,.749,.641),vec3(.764,.773,.732),cool);
			vec3 ground_primer=mix(vec3(.640,.571,.455),vec3(.503,.586,.565),cool);
			ground_primer=mix(ground_primer,vec3(.609,.480,.372),plain);
			vec3 finish=mix(top,ground_primer,band*.74);
			c=mix(c,finish,.66);
			// Narrow repairs vary along the length. Texture follows UV metres, not each triangle.
			float repair=smoothstep(.60,.735,broad.g)*smoothstep(.41,.73,skim.b)
				*(1.-smoothstep(.28,.57,abs(UV.y-1.37)));
			float scuff=(chipped-.52)*(.031+.017*nearf)+(broad.b-.5)*.041;
			v+=scuff+.034*repair;
			v-=.034*eave*smoothstep(.13,.62,skim.g);
			ROUGHNESS=max(ROUGHNESS,.89);
		}
		// Painted lower wall courses, uneven eroded lime at the toe and
		// moisture runs below actual apertures. Broader than micro-noise:
		// visible from a normal road view, still filtered to avoid shimmer.
		// Existing specially authored paint profiles remain intact.
		if(UV2.y<=.5 && gable<.5){
			float tex_band=.61+(.14*(broad.g-.5))+.024*(skim.b-.5);
			float toe_band=1.-smoothstep(tex_band-.022-max(fwidth(UV.y),.008),tex_band+.024+max(fwidth(UV.y),.008),UV.y);
			vec3 base_tint=mix(c*.73,vec3(.49,.47,.39),.32);
			c=mix(c,base_tint,toe_band*.73);
			if(panj_surface_finish){
				// Washable, muted mineral base paint, slightly darker than fresh lime.
				// Continuous metric height around an envelope; never over glazing.
				vec3 dado=mix(c*.81,vec3(.47,.49,.43),.29);
				c=mix(c,dado,toe_band*.77);
			}
			float top_edge=(1.-smoothstep(.020,.039+fwidth(UV.y),abs(UV.y-(tex_band+.055))));
			c=mix(c,c*1.15,top_edge*.36);
			float worn=smoothstep(.56,.73,.65*broad.g+.35*skim.r);
			float streaks=smoothstep(.52,.75,rain)*(1.-smoothstep(.20,1.46,UV.y));
			c=mix(c,vec3(.64,.54,.41),.12*worn*damp+.14*streaks);
			v+=.045*(skim.r-.5)-.036*streaks;
		}
		// Real weathered lime-coat microstructure with the village's own paint.
		// Use a metric vertical plane, not the mesh's screen-space derivatives.
		vec3 n_world=mat3(INV_VIEW_MATRIX)*NORMAL;
		vec2 face_m=vec2(abs(n_world.x)>.707 ? world_m.z : world_m.x,world_m.y);
		vec2 uv_photo=face_m/1.38;
		if(architecture_filter_v2){
			// Metric distance along the actual facade, including diagonal footprints.
			// A true horizontally level tangent avoids stretching the photographic grains.
			vec2 tangent=normalize(vec2(n_world.z,-n_world.x)+vec2(1e-10));
			uv_photo=vec2(dot(world_m.xz,tangent),world_m.y)/1.38;
		}
		vec4 coat_a=texture(plaster_study,uv_photo);
		vec4 coat_b=texture(plaster_study,uv_photo+vec2(.431,.679));
		vec4 plaster=mix(coat_a,coat_b,smoothstep(.25,.68,broad.b));
		float readable=1.-smoothstep(.020,.164,length(fwidth(uv_photo)));
		float exposure=mix(.62,.90,max(damp,eave));
		float wear=(plaster.r-.50)*(architecture_filter_v2 ? (.30+.16*exposure) : (.42+.20*exposure))*readable;
		float scar=smoothstep(.60,.82,skim.g)*(1.-smoothstep(.14,.72,abs(UV.y-.57)));
		c=mix(c,vec3(.42,.355,.272),scar*(1.-plaster.a)*.22*readable);
		v+=wear;
		AO=mix(1.,max(plaster.a,.64),readable*.60);
		AO_LIGHT_AFFECT=.21;
		vec2 coat_slope=(plaster.gb*2.-1.)*readable*(panj_surface_finish?.76:.58);
		if(!architecture_filter_v2)NORMAL=layered_normal(VERTEX,NORMAL,uv_photo,plaster.gb*2.-1.,readable*(panj_surface_finish?.76:.58));
		if(panj_architecture_pbr){
			// Fine-scale worn lime and exposed aggregates. Existing packed texture,
			// one additional sample reused across pigment, roughness and local normal.
			vec2 fine_uv=uv_photo*4.6;
			vec4 fine=texture(plaster_study,fine_uv);
			float micro=1.-smoothstep(.055,.27,length(fwidth(fine_uv)));
			float chips=smoothstep(.60,.79,skim.g)*(1.-plaster.a)*damp;
			v+=micro*(fine.r-.50)*.105-chips*.067*readable;
			AO*=mix(1.,max(fine.a,.73),micro*.22);
			if(architecture_filter_v2)coat_slope+=(fine.gb*2.-1.)*micro*.26;
			else NORMAL=layered_normal(VERTEX,NORMAL,fine_uv,fine.gb*2.-1.,micro*.26);
			ROUGHNESS=clamp(ROUGHNESS+(plaster.r-.5)*.08*readable-damp*.055,.72,.99);
			SPECULAR=.28;
			if(panj_surface_finish){
				// Retain the photographic rough plaster; deepen its low-frequency
				// mineral staining and uneven repainting. Use the samples already
				// fetched above (broad, skim and real plaster).
				float mineral=clamp(.58*broad.g+.42*skim.r,0.,1.);
				float patch=smoothstep(.40,.68,mineral);
				float salt=smoothstep(.54,.73,broad.b)*smoothstep(.46,.69,skim.g);
				float drip=smoothstep(.49,.69,rain)*damp;
				float sunfade=.08*patch+.045*salt;
				float lum=dot(c,vec3(.299,.587,.114));
				c=mix(vec3(lum),c,1.13);
				c=mix(c,vec3(.87,.825,.735),sunfade);
				c=mix(c,vec3(.49,.42,.32),damp*(.12+.11*drip)+chips*.09);
				v+=.18*(broad.g-.5)+.13*(skim.r-.5)-.045*drip;
				ROUGHNESS=clamp(ROUGHNESS+.10*(fine.a-.5),.72,.99);
				SPECULAR=mix(.22,.30,micro*(1.-damp));
			}
		}
		if(architecture_filter_v2){
			// Both layers have the same metric axes. Perturb the geometric normal
			// once rather than recomputing a tangent frame on a perturbed normal.
			NORMAL=layered_normal(VERTEX,NORMAL,uv_photo,coat_slope,.92);
			ROUGHNESS=clamp(ROUGHNESS+.035*(.66-plaster.a)*readable,.78,.98);
			// Distinguish pale reflective lime from the darker, damp plinth.
			c=mix(c,c*vec3(1.045,1.035,1.015),1.-damp);
			v+=.034*(1.-damp);
		}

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
		if(UV2.y>.5){
			// Heavier river-stone foundation for the lane, continuous around corners.
			float large_course=floor(UV.y*4.26);
			vec2 rnd=texture(surface_relief,vec2(UV.x*.86,UV.y*1.13)).gb-.50;
			vec2 p=UV*vec2(1.73,4.26)+rnd*.18;
			p.x+=.5*mod(large_course,2.);
			vec2 e=.5-abs(fract(p)-.5);
			mortar=1.-smoothstep(.014,.041+f,min(e.x*.84,e.y));
			stone=hash21(floor(p)+vec2(3.,0.));
			c=mix(c,vec3(.557,.521,.463),.46);
			c*=.84+.26*stone;
		}
		vec3 mat=texture(surface_relief,UV*.84+vec2(stone*.32)).rgb;
		vec4 mineral=vec4(.5,.5,.5,1.);
		vec2 mineral_uv=UV/0.72;
		if(architecture_filter_v2){
			mineral=texture(plaster_study,mineral_uv+vec2(stone*.32));
			// Preserve the existing mortar geometry and filtered course boundaries.
			// The photographic detail belongs to the mineral micro-surface only.
		}
		c*=.963+.068*(stone-.47)+.094*(mat.g-.47)+.073*(mat.r-.5);
		c=mix(c,c*.75+vec3(.018,.018,.018),mortar*mix(.46,1.,nearf));
		v=1.+.045*sig(abs(edge.y-.039),.008,f)*nearf;
		if(panj_architecture_pbr){
			// The physical shallow bevel darkens the mortar bed and catches sun
			// on irregular stone edges; shared UV metres stay stable at corners.
			vec2 turn=step(edge.xy,edge.yx)*sign(fract(cell)-.5);
			float readable=1.-smoothstep(.06,.30,fp);
			vec2 slope=turn*(1.-smoothstep(.015,.071,d))*readable;
			if(architecture_filter_v2){
				// Measured lime/mineral relief is solely a fine grain; the existing
				// large bevel remains the stone shape and mortar edge.
				float micro=1.-smoothstep(.035,.22,length(fwidth(mineral_uv)));
				slope=slope*.34+(mineral.gb*2.-1.)*.26*micro*(1.-mortar*.64);
				NORMAL=layered_normal(VERTEX,NORMAL,UV,slope,1.);
				c*=1.+(mineral.r-.5)*.26*micro;
			}else NORMAL=layered_normal(VERTEX,NORMAL,UV,slope,.34);
			AO=mix(1.,.70,mortar*readable);
			c*=1.-.092*mortar*readable;
			ROUGHNESS=mix(.83,.99,mortar);
			SPECULAR=.24;
			if(panj_surface_finish){
				// Weathered river-stone base: heterogeneous mineral colour follows
				// the existing stone identity; true bevel stays in the original normal.
				float ochre=smoothstep(.27,.78,stone);
				vec3 rock=mix(vec3(.46,.47,.455),vec3(.70,.61,.49),ochre);
				rock*=.92+.16*mat.r;
				c=mix(c,rock,(1.-mortar)*.56);
				c=mix(c,vec3(.56,.52,.45),mortar*.28);
				v+=.11*(mat.g-.5);
			}
		}
	}else if(tag>3.5 && tag<4.5){
		float streak=grain(vec2(UV.x*16.,UV.y*.58));
		float joints=sig(abs(fract(UV.x*4.75)-.5),.02,fwidth(UV.x)*4.75);
		float fibers=texture(surface_relief,UV*vec2(4.9,.84)).r;
		float marks=smoothstep(.52,.78,streak*.66+fibers*.34);
		float bare_edge=smoothstep(.33,.72,joints+streak*.18);
		c=mix(c,vec3(.405,.300,.208),(marks*.13+bare_edge*.36)*nearf);
		v=.89+.16*streak-.19*joints*nearf+.12*(fibers-.5)*nearf;
		if(panj_architecture_pbr){
			// Weathered joinery: smooth varnished ridges, matte exposed fibres.
			ROUGHNESS=mix(.48,.91,clamp(marks+bare_edge*.42,0.,1.));
			SPECULAR=.35;
			if(panj_surface_finish){
				// The existing timber profiles retain their actual relief and paint;
				// dry worn grain opens the varnish instead of uniformly plastic shine.
				c=mix(c,vec3(.38,.31,.23),(marks*.12+bare_edge*.13)*nearf);
				ROUGHNESS=mix(.43,.93,clamp(marks+bare_edge*.45,0.,1.));
			}
			float fdom=(fract(UV.x*16.+.5)-.5)*2.;
			vec2 slopes=vec2(fdom*(.24+.36*fibers),0.)*nearf;
			NORMAL=layered_normal(VERTEX,NORMAL,UV,slopes,.28);
		}
	}else if(tag>4.5 && tag<5.5){
		// The light and dark parts belong to the opaque pane: upper sky, a muted
		// horizon, and occasional fabric visible through the glass, no interior mesh.
		float code=floor((tag-5.)/.07+.5);
		float shelter=step(3.5,code);
		float mode=mod(code,4.);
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
		// Oblique windows pick up a subdued highlight from the sky direction.
		// Uses no screen texture, shadow maps, alpha or reflection capture.
		float angle=1.-max(0.0,dot(normalize(NORMAL),normalize(VIEW)));
		float glancing=angle*angle;
		vec3 reflected=reflect(-normalize(VIEW),normalize(NORMAL));
		vec3 world_up=normalize(mat3(VIEW_MATRIX)*vec3(0.,1.,0.));
		float sky_reflect=smoothstep(-.31,.56,dot(reflected,world_up));
		vec3 glass=mix(vec3(.225,.291,.290),c*vec3(.94,1.04,1.075),sky*.73+.09);
		glass=mix(glass,vec3(.41,.53,.58),sky_reflect*(.075+glancing*.23));
		glass=mix(glass,vec3(.55,.505,.43)*folds,cloth*.66);
		if(mode==3.){
			float lace=(1.-smoothstep(.36,.41,UV.y))*.31;
			glass=mix(glass,vec3(.47,.478,.424),lace);
		}
		float grime=(1.-smoothstep(.0,.16,UV.y))*(.31+.69*wave);
		c=mix(glass,vec3(.405,.408,.34),.14*grime)*mix(1.,.914,shelter);
		ROUGHNESS=.32+.11*cloth+.09*grime+.035*shelter;METALLIC=.04;SPECULAR=.35;
		if(panj_architecture_pbr){
			float fresnel=.04+.96*pow(clamp(angle,0.,1.),5.);
			vec3 outdoor=mix(vec3(.19,.22,.20),vec3(.52,.64,.70),sky_reflect);
			c=mix(glass*.86,outdoor,.08+.53*fresnel);
			c=mix(c,vec3(.41,.39,.32),grime*.23);
			ROUGHNESS=.20+.15*grime;METALLIC=0.;SPECULAR=.51;
		}
	}else if(tag>5.995 && tag<6.30){
		// Authored courtyard fabric, fired clay and timber; these IDs are not
		// used by the plaster houses. Reuse one stored filtered detail sample.
		bool clay=tag<6.07;
		bool cloth=tag>=6.07 && tag<6.17;
		bool end_cut=tag>6.245;
		vec2 surface_uv=clay
			? vec2(world_m.x*.83+world_m.z*.59,world_m.y)*vec2(1.87,2.56)
			: UV*(cloth?vec2(5.20,4.45):(end_cut?vec2(4.85,4.85):vec2(.64,8.05)));
		float detail=1.-smoothstep(.08,.62,length(fwidth(surface_uv)));
		vec3 wear=texture(surface_relief,surface_uv).rgb;
		if(clay){
			// The turned surface is continuous across the nine existing panels.
			// Fine wheel rings merge before becoming subpixel, and the damp
			// lower edge takes dust, not the shader for a plastered wall.
			float fade=1.-smoothstep(.085,.43,UV.y);
			float angle=UV.y*15.0;
			float rim=1.-smoothstep(.012,.085,abs(UV.y-.87));
			float patina=(.30+.70*wear.g)*fade;
			float rings=sin(angle*6.283185)*(1.-smoothstep(.14,.43,fwidth(angle)));
			c=mix(c,vec3(.523,.356,.247),.27*patina);
			v=.89+.16*(wear.r-.43)*detail+.036*rings+.050*rim;
			ROUGHNESS=mix(.96,.76,rim*(.40+.40*wear.b));
			SPECULAR=.19;
		}else if(cloth){
			// Existing striped canopy, not shiny waterproof plastic. Its shade
			// face and color remain visible even after the weave has merged.
			vec2 threads=UV*vec2(89.,97.);
			float weave=(cos(threads.x*6.283185)*cos(threads.y*6.283185))
				*(1.-smoothstep(.155,.48,max(fwidth(threads.x),fwidth(threads.y))));
			float lining=step(6.13,tag);
			float seam=(1.-smoothstep(.008,.029+fwidth(UV.x),min(UV.x,.456-UV.x)))*detail;
			v=.91+.156*(wear.g-.4)*detail+.040*weave-.064*seam-.021*lining;
			ROUGHNESS=.98;
			SPECULAR=.13;
		}else{
			float edge_dist=max(0.,min(UV.y,UV2.y-UV.y));
			float edge=end_cut?0.:(1.-smoothstep(.007,.038+fwidth(UV.y),edge_dist));
			float exposed=detail*edge*smoothstep(.30,.73,wear.g);
			float grain_x=(wear.r-.50)*(end_cut?.18:.29);
			// Existing solid seat geometry still reads like long seat slats.
			// Restrict the soft joints to wide, upward-facing sections; the
			// small solid posts and existing separate slats remain unbanded.
			vec3 up=mat3(VIEW_MATRIX)*vec3(0.,1.,0.);
			float seat=(end_cut?0.:1.)*step(.30,UV2.y)*smoothstep(.86,.98,dot(normalize(NORMAL),up));
			float rows=clamp(floor(UV2.y/.157+.5),2.,4.);
			float between=UV.y*rows/max(UV2.y,.01);
			float across=abs(fract(between+.5)-.5);
			float seam=seat*sig(across,.031,fwidth(between))*smoothstep(.010,.031,edge_dist);
			c=mix(c,vec3(.522,.411,.279),exposed*.38);
			c=mix(c,c*.71,seam*.74);
			v=.94+grain_x*detail-.032*exposed-.126*seam;
			ROUGHNESS=.94;
			SPECULAR=.19;
		}
	}else if(tag>15.5 && tag<19.){
		// Daylight filters under an existing lintel onto a recessed cloth/dark
		// backing. All color is lit normally: no emission at night, SSR, capture,
		// alpha overdraw, actual interior, or second rendering pass. UV.y points up.
		float motif=floor(tag-16.+.035);
		float handed=fract(tag-16.)>.12?-1.:1.;
		vec3 n=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
		vec3 vworld=normalize(mat3(INV_VIEW_MATRIX)*VIEW);
		vec3 tx=normalize(cross(vec3(0.,1.,0.),n))*handed;
		float cosv=max(.0,dot(n,vworld));
		vec2 ray=clamp(vec2(dot(tx,vworld),vworld.y)/max(.36,cosv),vec2(-1.8),vec2(1.8));
		vec2 uv=UV-ray*vec2(.082,.072); // ~8 cm back from the fixed glazing plane
		float aa=max(.004,min(.065,fp*.75));
		float y=clamp(uv.y,0.,1.);
		vec4 wear=texture(surface_relief,vec2(UV.x*.92+world_m.z*.017,UV.y*.67));
		vec3 well=mix(vec3(.101,.116,.119),vec3(.230,.227,.201),.2+.54*(1.-y));
		float jamb=min(min(uv.x,1.-uv.x),min(uv.y,1.-uv.y));
		well*=.75+.25*smoothstep(-.01,.19,jamb);
		float hem=.115+.025*cos(uv.x*12.);
		float coverage;
		vec3 linen;
		if(motif<.5){
			// Pair of half-drawn curtains. The narrow tie pinches at hand height;
			// the hem hangs free. One side is gathered more tightly than the other.
			float pinch=exp(-19.*(y-.39)*(y-.39));
			float left=.32-.19*pinch+.05*y;
			float right=.23-.12*pinch+.04*y;
			coverage=(1.-smoothstep(-aa,aa,min(uv.x-left,1.-uv.x-right)))*
				smoothstep(hem-aa,hem+aa,uv.y);
			linen=vec3(.74,.632,.477);
		}else if(motif<1.5){
			// A single side-drawn, full-height unbleached hanging behind shutters.
			float bound=.20+.25*y*y+.12*(1.-smoothstep(.0,.36,y));
			coverage=(1.-smoothstep(bound-aa,bound+aa,uv.x))*smoothstep(hem-aa,hem+aa,uv.y);
			linen=vec3(.77,.744,.657);
		}else{
			// Private lower sash: scalloped top on a half-height cafe/net curtain.
			float scallop=.58+.038*cos(uv.x*22.);
			coverage=(1.-smoothstep(scallop-aa,scallop+aa,uv.y))*smoothstep(.035-aa,.035+aa,uv.y);
			linen=vec3(.667,.697,.641);
		}
		float curtain_wave=uv.x*(motif>1.5?43.:54.)+.9*y+.8*y*y;
		float vis=1.-smoothstep(.7,2.55,fp*48.);
		float fold=.78+(.17*cos(curtain_wave)+.05*cos(curtain_wave*2.+.42))*vis;
		float foot_seam=1.-smoothstep(.012,.028+aa,abs(uv.y-hem-.040));
		linen*=fold*(.98+.045*wear.r-.14*foot_seam*vis);
		vec3 field=mix(well,linen,coverage*(.85+.11*smoothstep(.06,.36,jamb)));
		// The opposing horizon is a low-frequency village environment approximation,
		// not live geometry. The viewing direction moves it across the glazing;
		// it never slides with the tie-back or the grain fixed to the outer surface.
		vec3 r=reflect(-vworld,n);
		float ridge=.020+.035*r.x+.025*sin(6.2*r.z+1.4*r.x)+.021*sin(r.x*14.+r.z*8.);
		float sky=smoothstep(ridge-.025,ridge+.055,r.y);
		vec3 refl=mix(vec3(.237,.263,.237),vec3(.573,.672,.727),sky);
		float graz=1.-cosv;graz*=graz;
		c=mix(field,refl,.125+.46*graz);
		// Fixed glazing rebate and residue only along sill/corners, not a uniform
		// dirty overlay. Sash rails are still the original physical geometry.
		float lip=min(min(UV.x,1.-UV.x),min(UV.y,1.-UV.y));
		c*=.65+.35*smoothstep(.026,.085+aa,lip);
		float dust=(1.-smoothstep(.035,.19+wear.g*.10,UV.y))*(.26+.74*wear.b);
		c=mix(c,vec3(.491,.462,.382),dust*.27);
		ROUGHNESS=.205+.19*dust+.035*wear.g;SPECULAR=.59;METALLIC=.025;
		if(panj_architecture_pbr){
			// Dielectric facade glass: more reflection toward grazing angles,
			// transmitted colour below the glass, no alpha sorting or fake emission.
			float fresnel=.04+.96*pow(clamp(1.-cosv,0.,1.),5.);
			vec3 skyline=mix(vec3(.19,.225,.22),vec3(.59,.70,.76),sky);
			c=mix(field*.90,skyline,.13+.68*fresnel);
			c*=.68+.32*smoothstep(.026,.085+aa,lip);
			c=mix(c,vec3(.491,.462,.382),dust*.25);
			ROUGHNESS=.14+.20*dust+.055*wear.g;METALLIC=0.;SPECULAR=.51;
		}
	}else if(tag>8.5 && tag<9.5){
		float aa=max(.005,fwidth(UV.y));
		float slat=.031-abs(fract(UV.y/.071)-.5)*.071;
		float rim=smoothstep(.008,.018+aa,slat)*nearf;
		v=.76+.30*rim;
		SPECULAR=.20;
	}else if(tag>9.5 && tag<10.5){
		float drift=texture(surface_relief,UV*vec2(.86,.36)).g;
		v=.91+.13*drift;
		if(panj_architecture_pbr && tag>10.18 && tag<10.27){
			// Only the actual door/window fittings use the new metallic ID.
			METALLIC=.72;ROUGHNESS=mix(.29,.52,drift);SPECULAR=.46;
			v=1.;
		}
	}else if(tag>13.5 && tag<14.5){
		// Cast coping slabs on two authored frontage panels; same batch and collision.
		float local_u=UV.x-UV2.y;
		float drift=texture(surface_relief,vec2(local_u,UV.y)*vec2(.86,.36)).g;
		float phase=UV.x/.84+.23;
		float seam=(fract(phase+.5)-.5)*.84+(drift-.5)*.012;
		float aa=max(.001,fwidth(UV.x)*.65);
		float visible=(1.-smoothstep(15.,33.,length(VERTEX)))*(1.-smoothstep(.024,.074,aa));
		float bed=sig(abs(seam),.013,aa);
		float arris=sig(abs(seam-.027),.007,aa);
		float slab=hash21(vec2(floor(phase),8.));
		v=.91+.13*drift+visible*(.13*(slab-.5)-.34*bed+.085*arris);
		ROUGHNESS=mix(.89,.95,visible);
	}else if(tag>11.5){
		// Measured fired-clay / block courses on the authored masonry boundary faces only.
		// Continuous level courses don't restart at every 3 m of batched geometry.
		float block=step(12.5,tag);
		vec2 m=vec2(UV.x,world_m.y);
		vec2 rate=mix(vec2(3.86,11.36),vec2(2.54,5.16),block);
		vec3 fleck=texture(surface_relief,m*2.17).rgb;
		vec3 age=texture(surface_relief,m*vec2(.397,.536)).rgb;
		vec2 q=m*rate+(fleck.rg-.50)*mix(.14,.077,block);
		float row=floor(q.y);
		q.x+=.50*mod(row,2.)+.09*(hash21(vec2(row,8.))-.50);
		float kiln=hash21(floor(q));
		// Measure mortar in metres, rather than stretching the joints with each unit.
		vec2 edge=(.5-abs(fract(q)-.5))/rate;
		float seam=min(edge.x,edge.y);
		float px=max(.0008,max(fwidth(m.x),fwidth(m.y))*.47);
		float cover=1.-smoothstep(.0025-px,.006+px,seam);
		float resolved=1.-smoothstep(.009,.050,px);
		cover=mix(mix(.14,.087,block),cover,resolved);
		kiln=mix(.5,kiln,resolved); // merge subpixel unit colors along the lane
		vec3 clay=mix(vec3(.515,.327,.234),vec3(.686,.497,.359),kiln);
		vec3 stone=mix(vec3(.513,.502,.459),vec3(.641,.625,.556),kiln*.70);
		vec3 unit=mix(clay,stone,block)*clamp(mix(c.r/.585,c.r/.612,block),.89,1.07);
		unit*=.93+.16*(fleck.r-.22)+.135*(age.b-.5);
		float toe=(1.-smoothstep(.08,.67,UV.y))*(.65+.65*age.g);
		float lime=smoothstep(.45,.68,age.g)*smoothstep(.32,.68,fleck.b);
		unit=mix(unit,vec3(.715,.662,.541),lime*(.10+.41*toe));
		vec3 bedding=mix(vec3(.686,.604,.487),vec3(.478,.467,.425),block);
		c=mix(unit,bedding*(.90+.19*fleck.r),cover);
		float lip=(smoothstep(.004,.011,seam)-smoothstep(.011,.019,seam))*resolved;
		v=1.-.11*toe-.075*lip+.035*(age.r-.50);
		// A fired edge rolls into the softer mortar bed. Filtered, signed bevels
		// catch the real key light; not painted-on black seams or a new normal map.
		vec2 axis=step(edge.xy,edge.yx)*sign(fract(q)-.5);
		vec2 bevel=axis*(1.-smoothstep(.002,.017,seam))*resolved;
		if(architecture_filter_v2){
			// Existing painted brick units keep their dimensional course and
			// measured joint width. The shared real mineral study supplies
			// photographic fine texture only; not claimed as a specific brick scan.
			vec2 mineral_uv=m/.66;
			vec4 mineral=texture(plaster_study,mineral_uv);
			float micro=1.-smoothstep(.036,.25,length(fwidth(mineral_uv)));
			vec2 slopes=bevel*.24+(mineral.gb*2.-1.)*.20*micro*(1.-cover*.67);
			NORMAL=layered_normal(VERTEX,NORMAL,m,slopes,1.);
			c*=1.+(mineral.r-.5)*.35*micro;
			ROUGHNESS=mix(.88,.97,cover);
			SPECULAR=mix(.26,.20,cover);
		}else{
			NORMAL=layered_normal(VERTEX,NORMAL,m,bevel,.24);
			ROUGHNESS=.95;SPECULAR=.21;
		}
		if(UV2.y>3.5 && UV2.y<4.5){
			// Sparse mineral run-off follows the same physical joints.
			float phase=UV.x/.84+.23;
			float joint=floor(phase+.5);
			float drip_seed=hash21(vec2(joint,37.));
			float drop=max(0.,COLOR.a*2.-UV.y);
			float lateral=(phase-joint)*.84+(fleck.r-.5)*.024+(age.g-.52)*drop*.22;
			float line=sig(abs(lateral),.016+.021*(1.-smoothstep(.0,.15,drop)),px);
			float drip=step(.73,drip_seed)*line*(1.-smoothstep(.035,.17+drip_seed*.08,drop))*resolved;
			c=mix(c,vec3(.727,.698,.614),.36*drip);
		}
	}else if(tag>10.5){
		float patch=texture(surface_relief,UV*vec2(.62,.29)).r;
		float border=smoothstep(.20,.36,abs(fract(UV.x*.90)-.5));
		v=.94+.11*patch-.035*border;
	}else if(tag>7.5){
		float s=grain(world_m.xz*4.5);
		float wheel=grain(vec2(UV.x*5.,UV.y*.32));
		v=.85+.19*wheel+.14*s*nearf;
		if(tag>8.05){
			// Rolled apron edge and joints. Same footprint and elevation as the existing threshold.
			float side=abs(.5-UV.x);
			float fade=smoothstep(.28,.50,side);
			float joint=sig(abs(fract(UV.y*.96+.3)-.5),.012,max(.006,fwidth(UV.y)))*nearf;
			float toe=1.-smoothstep(.12,.29,UV.y);
			v-=.15*fade+.067*joint+.05*toe;
			c=mix(c,vec3(.49,.436,.35),fade*.34);
		}
	}
	// Authored opaque receiver faces only. Actual height travels in spare
	// vertex alpha; the UVs are in metres. No casing, sill, window pane,
	// gable, distant or uncapped wall is treated as a fictitious overhang.
	if(sky_shelter_day && COLOR.a<.95) {
		float visibility=1.-smoothstep(22.,55.,length(VERTEX));
		bool court=(tag>11.5 && tag<13.5);
		bool outer=(tag>1.99 && tag<2.20);
		if(court || outer) {
			float clearance=(court?2.:8.)*COLOR.a-UV.y;
			float sky_cut=near_shelf(clearance,court?.042:.255);
			float soil_cut=court?near_shelf(UV.y-.05,.14):0.;
			float occlusion=(1.-(1.-.72*sky_cut)*(1.-.52*soil_cut))*visibility;
			// AO preferentially affects indirect sky response; retain direct sun,
			// local mineral grain, seams and warm reflected light in the shade.
			float prior=court?1.:AO;
			AO=prior*(1.-occlusion);
			AO_LIGHT_AFFECT=court?.23:.21; // retain existing plaster direct-light weight even at the far cutoff
		}
	}
	c*=v;
	if(!OUTPUT_IS_SRGB){c=mix(c/12.92,pow(max((c+.055)/1.055,vec3(0)),vec3(2.4)),step(vec3(.04045),c));}
	ALBEDO=c;
}
