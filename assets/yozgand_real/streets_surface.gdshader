shader_type spatial;
render_mode cull_disabled;
#include "res://assets/yozgand_real/materials/normal_frame.gdshaderinc"
#include "res://game/yozgand/paved_after_rain.gdshaderinc"
#include "res://game/yozgand/pavement_photo.gdshaderinc"
uniform sampler2D dirt_study : hint_default_white,filter_linear_mipmap_anisotropic,repeat_enable;
uniform bool dirt_study_ready=false;
// Mipmapped linear data, only bound on explicit Ultra. The G/B channels are
// view-independent slopes; the change is not a second daylight-colored tile.
uniform sampler2D alluvial_detail : hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool alluvial_detail_ready=false;
uniform sampler2D aggregate_tile : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
// Linear data in a local 1024-m square. Original authored rotation; not surveyed crops.
uniform sampler2D field_seasons : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform sampler2D valley_macro : source_color, filter_linear_mipmap, repeat_disable;
uniform bool north_verge_finish = true;
varying vec2 ground_uv;
varying vec2 road_world_m;
varying vec2 physical_uv;
varying vec4 tint;
varying vec2 kind_width;
void vertex(){
	ground_uv=VERTEX.xz; road_world_m=(MODEL_MATRIX*vec4(VERTEX,1.)).xz; physical_uv=UV; kind_width=UV2; tint=COLOR;
}
vec3 to_working(vec3 rgb) {return OUTPUT_IS_SRGB?rgb:pow(max(rgb,vec3(0.0001)),vec3(2.2));}
void fragment(){
	vec2 p=ground_uv;
	float style=kind_width.x;
	float hw=max(kind_width.y,.1);
	float x=physical_uv.x;
	float dd=max(fwidth(p.x),fwidth(p.y));
	// Three filtered reads from one packed tile.
	vec3 grit=texture(aggregate_tile,p*.54).rgb;
	vec2 warp=vec2(.85749*p.x+.51450*p.y,-.51450*p.x+.85749*p.y);
	vec3 coarse=texture(aggregate_tile,warp*.092+vec2(.37,.71)).rgb;
	vec3 broad=texture(aggregate_tile,p*.015+vec2(.51,.11)).rgb;
	float g=grit.r-.5, body=coarse.g-.5, cloud=broad.g-.5;
	float stone=grit.g-.5;
	float edge=abs(x)/hw;
	float oblique=1.-smoothstep(.12,.75,dd);
	vec3 soil=vec3(.476,.408,.315);
	float rough=.94, spec=.16;
	float wheelbed=0.;
	float rut_slope=0.;
	// Paved lanes/paint and drainage-safe shoulders keep their existing
	// measured finish. Unsealed residential lanes and tracks now use a
	// separate, exposure-weighted gravel layer, not the asphalt/paint mask.
	// Fields, both rill beds, water, and actual plant strips stay untouched.
	bool is_photo_paved=style<.18;
	bool is_photo_shoulder=style>.435 && style<.45 && (hw>1.4 || hw<=.18);
	bool is_photo_paint=style>.85 && style<1.1;
	vec2 puv=road_photo_uv(road_world_m,body,cloud);
	vec2 pdx=dFdx(puv),pdy=dFdy(puv);
	vec3 geom_dx=dFdx(VERTEX),geom_dy=dFdy(VERTEX);
	float photo_cover=road_photo_coverage(dFdx(road_world_m),dFdy(road_world_m));
	bool photo_active=road_photo_ready && (is_photo_paved || is_photo_shoulder || is_photo_paint) && photo_cover>.001;
	float photo_gravel=is_photo_shoulder?1.:(is_photo_paved?smoothstep(.71,1.01,edge+body*.31):0.);
	vec4 road_study=vec4(.5,.5,.5,.9);
	if(photo_active)road_study=road_photo_sample(puv,pdx,pdy,photo_gravel);
	float photo_wet_relief=1.;
	float loose_road_relief=0.;
	if(style>1.1){
		if(!north_verge_finish){discard;}
		soil=tint.rgb;
		spec=.035;
	}
	else if(style<.18){
		// Continuous weathered binder repairs.
		float rem=coarse.g*.66+broad.g*.34+.055*(grit.g-.5);
		float patch=smoothstep(.608,.632,rem);
		float lip=1.-smoothstep(.0,.014,abs(rem-.618));
		float crack=coarse.b*smoothstep(.46,.69,broad.g)*(1.-patch*.85);
		vec3 worn=vec3(.348,.344,.327);
		soil=mix(worn,vec3(.273,.275,.266),patch);
		soil-=vec3(.030)*lip+vec3(.12)*crack;
		soil+=vec3(.33*g+.105*body+.07*cloud);
		float grit_bank=smoothstep(.70,1.01,edge+body*.52);
		soil=mix(soil,vec3(.487,.431,.338)+vec3(g*.36),grit_bank*.65);
		rough=mix(.90,.81,patch);
		if(photo_active){
			soil=road_photo_colour(soil,road_study,photo_gravel,photo_cover);
			rough=road_photo_roughness(rough,road_study,photo_gravel,photo_cover);
		}
		// A real two-lane road has a pair of contact paths in each lane;
		// use a single axle pair on a narrow shared road, fade through junctions.
		float lane_offset=max(hw*.5-.08,0.)*smoothstep(2.2,3.15,hw);
		float tyre_distance=abs(abs(abs(x+body*.16)-lane_offset)-.74);
		float wheel=(1.-smoothstep(.12,.46,tyre_distance))*tint.a*(1.-grit_bank);
		rough=max(.53,rough-.065*wheel);
		// Dielectric binder reflects at grazing angles; unsealed ground still
		// uses the existing dust response. No global reflection boost.
		spec=mix(.33+.025*wheel,.21,grit_bank);
		// Fine binder seals trace only irregular repair boundaries. Stable AA.
		float patch_aa=clamp(fwidth(rem)*.55,.001,.030);
		soil-=vec3(.021)*(1.-smoothstep(.003+patch_aa,.010+patch_aa,abs(rem-.620)));
		if(district_pavement_wetness>0.0){
			float film=rain_paving_film(1.-smoothstep(.73,.94,edge),coarse.g,broad.g,coarse.r);
			soil*=mix(1.,.54,film);
			vec3 optics=rain_paving_optics(film,oblique);
			rough=mix(rough,optics.x,film);
			spec=mix(spec,optics.y,film);
			photo_wet_relief=optics.z;
		}
	}else if(style<.39){
		// Metric tyre gauge; tracks fade at junctions.
		float compact=tint.a;
		float wheelpos=clamp(hw*.42,.64,.98);
		float offset=body*.29+cloud*.55;
		float lateral=abs(abs(x+offset)-wheelpos);
		float wheel=1.-smoothstep(.15,.57,lateral);
		wheelbed=wheel*compact*(1.-step(.32,style));
		// Broad shallow banks at wheel gauge, pinned to traffic direction. The
		// sim remains on the real terrain. Fine mineral relief pools on the crown
		// instead of being equally rough on both polished tracks and shoulders.
		float bank_lip=smoothstep(.15,.32,lateral)*(1.-smoothstep(.32,.56,lateral));
		float shoulder_sign=sign(x+offset)*sign(abs(x+offset)-wheelpos);
		rut_slope=-.14*shoulder_sign*bank_lip*compact*(1.-step(.32,style))*oblique;
		// Loose gravel on the crown and shoulder; fines in wheel paths.
		float bank=smoothstep(.61,1.01,edge+body*.30);
		float exposed=(1.-wheelbed)*(.47+.53*bank);
		float silt=smoothstep(.45,.69,.67*coarse.g+.33*broad.g);
		soil=mix(vec3(.513,.448,.350),vec3(.589,.515,.407),.24+silt*.52);
		soil=mix(soil,vec3(.479,.413,.318),wheelbed*(.56+.17*broad.r));
		soil+=vec3(1.,.94,.82)*(g*(.11+.30*exposed)+body*.11+cloud*.13+.07*stone*exposed);
		soil=mix(soil,vec3(.490,.430,.335)+vec3(g*.37+body*.13),bank*.47);
		rough=mix(.98,.92,wheelbed);
		// Real measured gravel only where loose stone is plausible. Rural
		// wheel lanes (.27) retain the soft, compact rut; foot/track (.36)
		// has no fabricated wheel gauge. Existing alluvium/soil stays below it.
		if(road_photo_ready && style>=.18 && photo_cover>.001){
			float patches=smoothstep(.33,.76,.58*coarse.g+.42*broad.g);
			loose_road_relief=photo_cover*exposed*(.22+.68*patches);
			if(loose_road_relief>.003){
				road_study=road_photo_sample(puv,pdx,pdy,1.);
				soil=road_photo_colour(soil,road_study,1.,loose_road_relief);
				rough=road_photo_roughness(rough,road_study,1.,loose_road_relief);
			}
		}
	}else if(style<.55){
		// Coarser angular aggregate and silt on the shoulder/rill bed, no decals.
		soil=vec3(.462,.404,.309)+vec3(1.,.94,.82)*(g*.74+stone*.16+body*.16+cloud*.16);
		if(photo_active && is_photo_shoulder){
			soil=road_photo_colour(soil,road_study,1.,photo_cover);
			rough=road_photo_roughness(rough,road_study,1.,photo_cover);
		}
	}else if(style<.75){
		// Warped cultivation rows on existing parcels.
		vec3 season=texture(field_seasons,(p-vec2(-384.,-576.))/1024.).rgb;
		float interior=smoothstep(.04,.96,season.b+body*.16+cloud*.15);
		float crop=smoothstep(.03,.97,season.r+.24*cloud+.12*body);
		float turn=season.g*(.73+.21*coarse.g);
		vec3 dry=vec3(.512,.452,.327);
		vec3 planted=vec3(.366,.409,.237);
		vec3 plot=mix(mix(dry,planted,crop),tint.rgb,.14);
		vec3 headland=vec3(.521,.466,.353);
		plot=mix(plot,headland,turn);
		float footprint=max(fwidth(x),.001);
		float row_fade=1.-smoothstep(.16,.81,footprint);
		float row=cos(x*5.2+body*.60+cloud*1.33);
		float windrow=sin(x*.68+cloud*.84+physical_uv.y*.0054);
		float broad_row_fade=1.-smoothstep(.68,4.1,footprint);
		float stalk=(.35+.65*crop)*(1.-turn);
		plot*=.995+.112*cloud+.099*body+.154*g*oblique+
			(.061*row*row_fade+.026*windrow*broad_row_fade)*stalk;
		// Opaque terrain-matched feather.
		if(interior<.998){
			vec3 source=texture(valley_macro,p/1920.+.5).rgb;
			vec3 display_rgb=OUTPUT_IS_SRGB?source:pow(max(source,vec3(0.)),vec3(1./2.2));
			vec3 loam=vec3(.505,.440,.345);
			vec3 under=mix(loam,clamp(display_rgb,loam*.74,loam*1.22),.72);
			plot=mix(under*(1.+.085*g),plot,interior);
		}
		soil=plot;
		rough=.98;spec=.07;
	}else if(style>.76 && style<.79){
		// Seasonal fine silt. No permanent blue ribbon, no invented river.
		float core=1.-smoothstep(.18,.99,edge+body*.18);
		float damp=clamp(district_pavement_wetness,0.,1.)*core;
		soil=mix(vec3(.423,.359,.244),vec3(.258,.224,.166),(.21+.79*damp)*core);
		soil+=vec3(.43*g+.15*body+.08*cloud);
		rough=.97-.27*damp;
		spec=.07+.11*damp;
	}else if(style<.85 && hw<.15){
		// Seasonal roadside runnel: silt dries back into the bank between damp pockets.
		float wet=smoothstep(.34,.66,coarse.g*.63+broad.g*.37);
		float hollow=1.-smoothstep(.10,.96,abs(x/hw+body*.60));
		vec3 bed=vec3(.462,.404,.309)+vec3(1.,.94,.82)*(g*.63+stone*.16+body*.16+cloud*.16);
		soil=mix(bed,vec3(.314,.283,.218)+vec3(g*.19+stone*.05),hollow*(.13+.81*wet));
		rough=.96-.11*wet*hollow; spec=.08;
	}else if(style<.85){
		// Wider transverse rill retains the existing water treatment.
		float bank=smoothstep(.40,1.01,edge+body*.65);
		float ripple=sin(physical_uv.y*7.3+x*11.+body*3.)*oblique;
		soil=mix(vec3(.276,.346,.298),vec3(.39,.359,.267),bank);
		soil+=vec3(.12*body+.10*cloud+.015*ripple+g*(.045+.22*bank));
		rough=mix(.41,.86,bank);spec=.31;
	}else{
		// Old shoulder paint: dirt and feathered chips expose the substrate.
		float paint=smoothstep(.305+.065*edge,.34+.065*edge,grit.g+coarse.g*.32);
		if(photo_active && is_photo_paint)paint*=road_photo_paint_wear(road_study,photo_cover);
		soil=mix(vec3(.355,.339,.292),vec3(.699,.674,.55),paint)+vec3(.24*g+.19*body+.14*cloud);
	}
	// Only the existing cyan verge strip of the first north-road leg; this
	// is not the transverse authored ditch, a new surface area or a river.
	if(north_verge_finish && p.x>34.45 && p.x<43.5 && p.y>-323.2 && p.y<-281.3 && (style>.79 && style<.81 || style>.415 && style<.425)){
		vec2 t=normalize(vec2(19.60,110.67));
		vec2 rel=p-vec2(31.92,-322.01);
		float z=dot(rel,t);
		float lateral=dot(rel,vec2(t.y,-t.x));
		if(abs(lateral-2.98)<.256 && z>=0.0 && z<37.4){
			float fade=smoothstep(.04,1.04,z)*(1.-smoothstep(26.,37.4,z));
			float stain=clamp(.42+body*.71+cloud*.72+.12*sin(z*1.88+grit.r*.70),0.,1.);
			float end=clamp((.5+g*.67+stone*.27),.08,.92);
			vec3 grains=mix(vec3(.382,.329,.242),vec3(.491,.435,.333),end);
			vec3 silt=mix(vec3(.271,.264,.192),vec3(.402,.344,.235),stain*stain);
			float damp=(1.-smoothstep(.19,.89,edge))*(.64+.30*stain);
			soil=mix(soil,mix(grains,silt,damp),fade);
			rough=mix(rough,.87-.27*damp,fade);
			spec=mix(spec,.12+.06*damp,fade);
		}
	}
	if(dirt_study_ready && style>=.18 && style<.55 && !(photo_active && is_photo_shoulder)){
		vec2 road_tex=warp/2.8+vec2(body,stone)*.040;
		vec4 photo=texture(dirt_study,road_tex);
		// Orient the metric cross-track slope in view space without another texture
		// read or per-pixel world-space search for the nearest road segment.
		if(style<.32){
			vec3 across=cross(dFdy(VERTEX),NORMAL)*dFdx(x)+cross(NORMAL,dFdx(VERTEX))*dFdy(x);
			float handed=sign(dot(dFdx(VERTEX),cross(dFdy(VERTEX),NORMAL)));
			NORMAL=normalize(NORMAL+across*(handed*inversesqrt(max(dot(across,across),1e-12)))*rut_slope);
		}
		// Traffic also flattens the stone relief.
		float detail_strength=oblique*(style<.32 ? mix(.48,.16,wheelbed) : (style<.39 ? .77 : .59));
		float pebble=smoothstep(.33,.78,photo.r);
		soil=mix(soil,soil*mix(.70,1.24,pebble),detail_strength);
		NORMAL=layered_normal(VERTEX,NORMAL,road_tex,photo.gb*2.-1.,detail_strength*.70);
		AO=mix(1.,max(.53,photo.a),detail_strength*.54);
		AO_LIGHT_AFFECT=.16;
	}
	// Distinguish a loose crown and lag gravel bank from the pressed, finer soil
	// in vehicle paths. Strip UVs are metres, not normalized mesh coordinates.
	// Rill water (.8), its 25 cm bed (.42) and the transverse 1.32 m bed are
	// excluded, as are fields, painted lines and grass.
	if(alluvial_detail_ready && ((style>.25 && style<.38) || (style>.435 && style<.45 && hw>1.40))){
		float near_fade=(1.-smoothstep(.035,.135,dd))*(1.-smoothstep(10.,24.,length(VERTEX)));
		if(near_fade>.003){
			float road_edge=smoothstep(.66,.99,edge+body*.38);
			bool outer=style>.43;
			float side_bank=outer?1.:road_edge;
			float supply=clamp(.27+.62*side_bank+.32*body+.19*cloud,.10,1.);
			float loose=(1.-.96*wheelbed)*supply*near_fade;
			// Sample once on the existing road plane. Long-wavelength offsets
			// and patches of exposure keep the 2.54 m tile from forming a grid.
			vec2 metric=physical_uv/2.54+vec2(body,cloud)*.27;
			vec4 kit=texture(alluvial_detail,metric);
			float rocks=kit.r-.5;
			float dry=smoothstep(.43,.64,.71*coarse.g+.29*broad.g);
			float fissure=kit.a*dry*side_bank*near_fade;
			soil*=vec3(1.)+vec3(1.07,1.10,1.15)*(rocks*loose)-vec3(.32)*fissure;
			NORMAL=layered_normal(VERTEX,NORMAL,metric,kit.gb*2.-1.,.91*loose);
			// Shallow broken tread bars pressed in fine silt at real tyre gauge.
			// Restrict to short runs of dry street; no clean continuous racing stripes.
			if(style<.32){
				float wheel_pos=clamp(hw*.42,.64,.98);
				float dx=abs(x+body*.29+cloud*.55)-wheel_pos;
				float tire=(1.-smoothstep(.090,.158,abs(dx)))*tint.a;
				float phase=physical_uv.y*5.35+abs(dx+.018)*3.75+body*.31;
				float stamp=abs(fract(phase)-.5);
				float aaw=clamp(fwidth(phase)*.64,.018,.42);
				float ridge=1.-smoothstep(.09-aaw,.09+aaw,stamp);
				float damp_path=smoothstep(.46,.63,coarse.g+.16*cloud);
				float impression=tire*damp_path*near_fade*(1.-smoothstep(.16,.66,fwidth(phase)));
				soil*=1.-.23*ridge*impression;
				rough=mix(rough,.83,.59*impression);
			}
		}
	}
	if(photo_active){
		float relief=(is_photo_paint?.16:mix(.42,.75,photo_gravel))*photo_cover*photo_wet_relief;
		NORMAL=road_photo_normal(NORMAL,geom_dx,geom_dy,pdx,pdy,road_study,relief);
	}else if(loose_road_relief>.003){
		NORMAL=road_photo_normal(NORMAL,geom_dx,geom_dy,pdx,pdy,road_study,.63*loose_road_relief);
	}
	// Only the existing 32cm hard shoulder/coping strip of town roads.
	// Its real metric UV follows the lane; each cut stone now has a bevel,
	// mortar and local dust, not the indistinct same asphalt as the road.
	if(style>.435 && style<.45 && hw<=.18){
		float course=physical_uv.y/.63;
		float lip=abs(fract(course+.5)-.5)*.63;
		float aa=max(.003,min(.052,fwidth(physical_uv.y)));
		float bed=1.-smoothstep(.009,.017+aa,lip);
		float chamfer=smoothstep(.009,.024,lip)*(1.-smoothstep(.024,.043+aa,lip));
		float edge_bevel=smoothstep(hw-.035,hw,abs(x));
		float stable=1.-smoothstep(.05,.24,dd);
		vec3 stone=mix(vec3(.57,.54,.46),vec3(.69,.65,.54),coarse.b);
		stone+=vec3(.105*(grit.r-.50)+.068*cloud);
		soil=mix(stone,vec3(.385,.367,.316),bed*stable*.86);
		soil+=vec3(.075*chamfer*stable-.071*edge_bevel);
		rough=.89+.08*bed;spec=.18;
		AO=1.-.18*bed*stable;AO_LIGHT_AFFECT=.17;
		float fold=sign(fract(course+.5)-.5)*chamfer*stable;
		NORMAL=layered_normal(VERTEX,NORMAL,physical_uv,vec2(0.,fold),.21);
	}
	ALBEDO=to_working(clamp(soil,vec3(.025),vec3(.92)));
	ROUGHNESS=rough;SPECULAR=spec;
}
