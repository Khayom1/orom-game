shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://assets/yozgand_real/materials/normal_frame.gdshaderinc"
#include "res://game/yozgand/settlement_cover.gdshaderinc"
#include "res://game/yozgand/soil_gravel_finish.gdshaderinc"
uniform sampler2D ground_contacts : hint_default_black,filter_linear_mipmap,repeat_disable;
uniform sampler2D dirt_study : hint_default_white,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D macro_image : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D detail_image : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D garden_cover : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform sampler2D lane_contact : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform bool north_verge_finish = true;
uniform bool ultra_planted=false;
uniform sampler2D plant_relief : hint_default_black,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D planted_beds : hint_default_black,filter_linear_mipmap,repeat_disable;
varying vec2 ground_m;
void vertex() { ground_m = VERTEX.xz; }
void fragment() {
	vec3 rgb = texture(macro_image, UV).rgb;
	// Bright 10 m mixed pixels (metal roofs etc.) are not bright patches of soil.
	// Keep the real broad covariance, bound its contrast around neutral river-valley loam.
	vec3 source_display = OUTPUT_IS_SRGB ? rgb : pow(max(rgb, vec3(0.0)), vec3(1.0 / 2.2));
	vec3 loam = vec3(0.505, 0.440, 0.345);
	vec3 soil = mix(loam, clamp(source_display, loam * 0.74, loam * 1.22), 0.72);
	vec2 guv = (ground_m - vec2(-360.0,-505.0)) / 920.0;
	// Exact original inclusive mask; never fetch the garden outside it.
	// Capture the original UV gradients before the non-uniform branch.
	vec2 gux=dFdx(guv),guy=dFdy(guv);
	float grass=0.;
	if(min(guv.x,guv.y)>=0. && max(guv.x,guv.y)<=1.){
		grass=textureGrad(garden_cover,guv,gux,guy).r;
	}
	float spread = texture(detail_image, ground_m * 0.09).r;
	vec3 leaf = mix(vec3(0.335,0.360,0.188),vec3(0.430,0.458,0.282),spread);
	soil = mix(soil, leaf, clamp(grass * 1.42, 0.0, 0.84));
	// One intentionally authored village lane, no z-fighting overlays. R=wall
	// contact, G=worn apron dust, B=untraveled edges. Outside this small tile
	// the original soil, prior landscape composition, and geometry remain exact.
	vec2 lu=(ground_m-vec2(-66.,173.))/vec2(82.,80.);
	if(min(lu.x,lu.y)>0. && max(lu.x,lu.y)<1.){
		vec3 mask=texture(lane_contact,lu).rgb;
		float mid=texture(detail_image,ground_m*.31).r;
		float dust=texture(detail_image,ground_m*2.24).r;
		float comp=smoothstep(.03,.84,mask.g);
		vec3 sweep=mix(vec3(.466,.399,.306),vec3(.567,.478,.363),dust*.62+mid*.38);
		vec3 gravel=mix(vec3(.426,.365,.279),vec3(.572,.540,.430),mid);
		soil=mix(soil,sweep,comp*.62);
		soil=mix(soil,gravel,min(mask.r*.52+mask.b*.18,.59));
		float verde=pow(mask.b,1.37)*smoothstep(.19,.63,mid);
		soil=mix(soil,mix(vec3(.286,.333,.176),vec3(.437,.442,.267),mid),verde*.66);
		soil*=1.-mask.r*(.095+.073*dust);
	}
	// Earth cannot read as stretched aerial-image colour at walking height.
	// Shared metre-space mineral beds, fine grit and normal relief are only
	// added to the existing soil; roads, field overlays and collisions stay owned
	// by their own authored surfaces. Fade by pixel footprint at low angles.
	float foot=max(fwidth(ground_m.x),fwidth(ground_m.y));
	float near_ground=1.-smoothstep(.045,.50,foot);
	float middle=1.-smoothstep(.20,2.4,foot);
	float fine=texture(detail_image,ground_m*vec2(1.71,1.33)).r;
	vec2 rotated=vec2(ground_m.x*.88+ground_m.y*.47,ground_m.y*.88-ground_m.x*.47);
	float body=texture(detail_image,rotated*.292+vec2(.17,.63)).r;
	float lens=texture(detail_image,rotated*.083+vec2(.51,.19)).r;
	float guard=(1.-min(grass*1.3,.86));
	float bedding=smoothstep(.28,.71,body*.60+lens*.40);
	vec3 mineral=mix(vec3(.409,.356,.272),vec3(.607,.537,.415),bedding);
	soil=mix(soil,mineral,guard*(.12+.20*middle));
	float flakes=smoothstep(.62,.83,fine)*smoothstep(.34,.61,body);
	soil*=1.+guard*(.19*(body-.5)*middle+.31*(fine-.5)*near_ground);
	soil=mix(soil,vec3(.614,.574,.490),guard*flakes*.16*near_ground);
	float depth=(fine*.51+body*.49)*.009*near_ground*guard;
	vec3 dx=dFdx(VERTEX),dy=dFdy(VERTEX);
	vec3 gx=cross(dy,NORMAL),gy=cross(NORMAL,dx);
	float det=dot(dx,gx);
	vec3 relief=gx*dFdx(depth)+gy*dFdy(depth);
	NORMAL=normalize(NORMAL*max(abs(det),.00001)-sign(det)*relief);
	// Existing outward verge at north road 377633444:0. No fake wet region
	// beyond the rendered gutter. One original detail reuse and no overlay.
	float grain = texture(detail_image, ground_m * 0.53).r;
	if(north_verge_finish && ground_m.x>34.5 && ground_m.x<45.5 && ground_m.y>-323.0 && ground_m.y<-281.0){
		vec2 t=normalize(vec2(19.60,110.67));
		vec2 gp=ground_m-vec2(31.92,-322.01);
		float s=dot(gp,t);
		float q=dot(gp,vec2(t.y,-t.x));
		float ends=smoothstep(.12,2.14,s)*(1.-smoothstep(26.,37.4,s));
		float dirt_grain=.56*grain+.44*spread;
		float shelf=3.45+.39*sin(s*.73)+.25*sin(s*1.66+1.2);
		float inner=smoothstep(2.74,3.05,q)*(1.-smoothstep(shelf,shelf+1.72,q))*ends;
		float edge=sin(s*1.3+q*.49)*.13+grain*.32+spread*.56;
		float grass_verge=smoothstep(3.48,3.79,q)*(1.-smoothstep(4.12,5.46,q))*smoothstep(.11,.72,edge)*ends;
		vec3 sandy=mix(vec3(.314,.280,.200),vec3(.507,.438,.315),smoothstep(.14,.72,dirt_grain));
		vec3 verge=mix(vec3(.383,.383,.232),vec3(.514,.493,.335),grain);
		soil=mix(soil,sandy,inner*.72);
		soil=mix(soil,verge,grass_verge*.58);
	}
	// Photographic contact and stone facets inform the dry-earth finish, not its colour.
	vec2 dirt_uv=rotated/2.8+vec2(body,lens)*.038;
	vec2 dirt_dx=dFdx(dirt_uv),dirt_dy=dFdy(dirt_uv);
	float dirt_read=guard*(1.-smoothstep(.028,.42,foot));
	vec2 contact_uv=(ground_m-vec2(-412.,-462.))/1024.;
	vec2 contact_dx=dFdx(contact_uv),contact_dy=dFdy(contact_uv);
	bool in_contact=min(contact_uv.x,contact_uv.y)>0. && max(contact_uv.x,contact_uv.y)<1.;
	vec3 scene_edges=vec3(0.);
	if(in_contact){scene_edges=textureGrad(ground_contacts,contact_uv,contact_dx,contact_dy).rgb;}
	vec4 dirt=vec4(.5,.5,.5,1.);
	if(dirt_read>0. || scene_edges.g>0.){
		dirt=textureGrad(dirt_study,dirt_uv,dirt_dx,dirt_dy);
	}
	AO_LIGHT_AFFECT=.16;
	if(dirt_read>0.){
		float grit_band=smoothstep(.25,.66,dirt.r);
		soil=mix(soil,soil*mix(.77,1.20,grit_band),dirt_read*.78);
		AO=mix(1.,max(.53,dirt.a),dirt_read*.60);
		vec3 cross_y=cross(dy,NORMAL),cross_x=cross(NORMAL,dx);
		vec3 tangent=cross_y*dirt_dx.x+cross_x*dirt_dy.x;
		vec3 bitangent=cross_y*dirt_dx.y+cross_x*dirt_dy.y;
		float scale=inversesqrt(max(max(dot(tangent,tangent),dot(bitangent,bitangent)),1e-12));
		vec2 slope=(dirt.gb*2.-1.)*(dirt_read*.67);
		NORMAL=normalize(NORMAL+tangent*slope.x*scale+bitangent*slope.y*scale);
	}else{
		AO=1.;
		NORMAL=normalize(NORMAL);
	}
	// Same mineral layer and exposure logic: no mip, world scale, or tint change.
	vec2 gx_m=dFdx(ground_m),gy_m=dFdy(ground_m);
	vec2 gravel_uv=mineral_layer_uv(ground_m,body,lens);
	vec2 gravel_dx=dFdx(gravel_uv),gravel_dy=dFdy(gravel_uv);
	float gravel_resolved=mineral_layer_coverage(gx_m,gy_m);
	float mineral_exposure=(1.-smoothstep(.12,.54,grass))*
		smoothstep(.43,.77,.67*body+.33*lens)*guard*gravel_resolved;
	float soil_roughness=.95;
	if(soil_gravel_ready && mineral_exposure>.003){
		vec4 gravel_sample=textureGrad(soil_gravel_scan,gravel_uv,gravel_dx,gravel_dy);
		soil=mineral_layer_colour(soil,gravel_sample,mineral_exposure);
		NORMAL=mineral_layer_normal(NORMAL,dx,dy,gravel_dx,gravel_dy,gravel_sample.gb,mineral_exposure);
		soil_roughness=mineral_layer_roughness(soil_roughness,gravel_sample,mineral_exposure);
	}
	if(in_contact){
		float plant_fragment=smoothstep(.32,.66,.64*body+.36*lens);
		float shade=scene_edges.r;
		vec3 silt=vec3(.555,.478,.356)*mix(.84,1.16,dirt.r);
		vec3 low_growth=mix(vec3(.37,.38,.23),vec3(.46,.45,.26),fine);
		soil=mix(soil,silt,scene_edges.g*.54);
		soil=mix(soil,low_growth,scene_edges.b*plant_fragment*.58);
		soil*=1.-shade*(.155+.10*body);
		AO=min(AO,1.-shade*.27);
	}
	// Original planting relief on the existing authored rear crops only. Orchard
	// floors, public ways, buildings and family/civic pads stay outside the mask.
	if(ultra_planted && grass>.035 && min(guv.x,guv.y)>0. && max(guv.x,guv.y)<1.){
		vec3 bed=texture(planted_beds,guv).rgb;
		if(bed.r>.018){
			float yaw=(bed.g-.5)*3.14159265;
			vec2 axis=vec2(cos(yaw),sin(yaw));
			float cross_m=dot(ground_m,vec2(-axis.y,axis.x));
			float along_m=dot(ground_m,axis);
			// Mounds and paired drill lines share metre-scale planting direction.
			// Footprint filtering gradually replaces individual plants with field colour.
			float drift=.065*sin(along_m*.079)+.047*(body-.5);
			float phase=(cross_m+drift)/1.38;
			float fp=max(foot/1.38,.001);
			float detail=1.-smoothstep(.12,.51,fp);
			float row=.5+.5*cos(6.2831853*phase);
			float warmth=smoothstep(.23,.75,lens*.42+body*.34+spread*.24);
			vec3 earth=mix(vec3(.369,.317,.222),vec3(.504,.440,.300),.39*body+.61*spread);
			// Bare lanes/narrow ridges do not turn into bright flat stripes in the distance.
			// Source tile depicts distinct clumps: separate leaves, bare misses, darker roots.
			vec3 sprouts=texture(plant_relief,vec2(along_m/4.8+body*.030,phase*.5)).rgb;
			float vari=smoothstep(.13,.84,.51*lens+.49*spread);
			float growth=bed.b*(.52+.48*vari);
			float contact=sprouts.b*growth;
			vec3 crown=mix(vec3(.244,.314,.134),vec3(.447,.490,.225),warmth*.28+.70*sprouts.g);
			vec3 clod=earth*(1.-.19*contact)*(.991+(row-.50)*.026*detail*bed.b);
			clod=mix(clod,crown,clamp(sprouts.r*growth*1.85,0.,1.));
			float weight=bed.r*smoothstep(.045,.34,grass)*.90;
			soil=mix(soil,clod,weight);
			// Analytic slope in world metres: no derivative inside a non-uniform branch.
			float pitch=.054*sin(6.2831853*phase)*detail*bed.b*weight;
			vec2 transverse=vec2(-axis.y,axis.x);
			vec3 slope=(VIEW_MATRIX*vec4(transverse.x,0.,transverse.y,0.)).xyz;
			NORMAL=normalize(NORMAL+slope*pitch);
		}
	}
	soil=settlement_soil(ground_m,soil,spread,body,foot);
 soil=frontage_finish(ground_m,soil,spread,body,dFdx(ground_m),dFdy(ground_m));
	if (!OUTPUT_IS_SRGB) { soil = pow(soil, vec3(2.2)); }
	ALBEDO = soil * mix(0.94, 1.06, grain);
	ROUGHNESS = soil_roughness;
	SPECULAR = .13; // subdued dielectric mineral reflection, never emission
}
