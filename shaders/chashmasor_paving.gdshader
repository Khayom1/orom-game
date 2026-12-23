shader_type spatial;
render_mode cull_disabled;

// Town source map defines the exact walked surface. Stone seams, wear,
// tactile paint and the engraved ceramic accents are rendered at scale.
uniform sampler2D plan : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D aggregate : source_color, filter_linear_mipmap, repeat_enable;
uniform float wet;
#include "res://game/yozgand/panj_surface_detail.gdshaderinc"
#include "res://game/yozgand/pavement_photo.gdshaderinc"
uniform bool panj_stone_detail=false;
varying vec2 metres_world;
void vertex(){metres_world=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;}

float arc_band(float r,float center,float width,float aa) {
	return 1.0-smoothstep(width-aa,width+aa,abs(r-center));
}

vec3 mosaic(vec2 p,vec3 source,float aa) {
	vec2 q=p-vec2(45.7,58.4);
	float r=length(q);
	if (r>2.49 && r<3.59) {
		// Narrow, parallel glazed courses and a repeating terracotta lozenge;
		// linear model-space widths stay sharp at a standing camera.
		float band=arc_band(r,3.185,.061,aa);
		float companion=arc_band(r,3.327,.028,aa);
		float angle=atan(q.y,q.x)*1.9098593;
		float tang=abs(fract(angle+.5)-.5)*1.406;
		float diamond=1.0-smoothstep(.126-aa,.126+aa,tang+abs(r-2.756)*1.14);
		float field=arc_band(r,2.965,.464,aa);
		vec3 light_clay=vec3(.605,.522,.363);
		vec3 patina_blue=vec3(.085,.244,.221);
		vec3 clay=vec3(.389,.167,.101);
		vec3 pal=light_clay*(.91+.106*sin(floor(angle+.5)*3.42));
		vec3 ring=mix(pal,patina_blue,clamp(band+companion*.79,0.,1.));
		ring=mix(ring,clay,diamond);
		return mix(source,ring,field);
	}
	return source;
}

void fragment() {
	vec4 mask=texture(plan,UV);
	// Eighty by ninety-six metres share the same draw; shade only authored
	// pavement pixels. Empty gardens remain the streamed native terrain.
	if(mask.a<.46) {discard;}
	vec2 p=UV*vec2(80.,96.);
	vec3 pigment=mask.rgb;
	float aperture=max(fwidth(p.x),fwidth(p.y));
	float aa=clamp(aperture*.75,.003,.085);
	pigment=mosaic(p,pigment,aa);
	vec3 quarry=texture(aggregate,p*vec2(.38,.48)).rgb;
	vec3 pebbles=texture(aggregate,p*1.62).rgb;
	float stone=dot(quarry,vec3(.28,.55,.17));
	float grain=dot(pebbles,vec3(.34,.47,.19));
	float chroma=max(max(pigment.r,pigment.g),pigment.b)-min(min(pigment.r,pigment.g),pigment.b);
	float brightness=dot(pigment,vec3(.29,.54,.17));
	float slabs=smoothstep(.029,.074,chroma)*smoothstep(.075,.26,brightness);
	float paint=smoothstep(.64,.81,brightness);
	float tarmac=1.-smoothstep(.016,.071,chroma);
	vec2 tile=p/vec2(.461,.334);
	tile.x+=mod(floor(tile.y),2.)*.5;
	vec2 s=.5-abs(fract(tile)-.5);
	vec2 brick=floor(tile);
	float tile_variation=fract(dot(mod(brick,vec2(109.,79.)),vec2(.317,.719)));
	float close_detail=1.-smoothstep(.025,.095,aperture);
	float mortar=smoothstep(.006,.056,min(s.x,s.y));
	float eased=smoothstep(.026,.108,min(s.x,s.y));
	float detail_fade=1.-smoothstep(.029,.074,aperture);
	float margin=min(80.-p.x,96.-p.y);
	float transition=min(smoothstep(0.,3.90,margin),smoothstep(.0,2.72,p.y));
	float rockiness=clamp(.13+stone*.72+grain*.38,.07,.93);
	float paint_keep=paint*smoothstep(.05,.30,p.y);
	if(max(transition,paint_keep)<rockiness-.065) {discard;}
	// Pale aged tarmac, dirt near transfer seams, and subtle glaze ageing.
	// Weather and paint retain readable crossings rather than a noisy decal.
	float weathered=.955+.078*sin(p.x*.45+sin(p.y*.47)*.74)*sin(p.y*.24+p.x*.095);
	float thermal_patch=1.-.045*smoothstep(.74,.91,stone)*smoothstep(.49,.74,grain);
	float joints=(.25*(1.-mortar)+.083*(1.-eased))*detail_fade*slabs;
	vec3 tone=pigment*(.908+(stone-.22)*.26+(grain-.22)*(.26+.11*tarmac));
	tone*=mix(1.,weathered*thermal_patch,tarmac);
	tone*=1.+slabs*(tile_variation-.50)*.134*detail_fade-joints;
	tone=mix(tone,tone*vec3(.92,.94,.965),tarmac*.65);
	tone*=1.-(1.-transition)*.14;
	tone=mix(tone,tone*(.91+.20*grain),paint*.65*close_detail);

	float relief=(mortar*.013+eased*.006)*slabs+grain*.007;
	vec3 dx=dFdx(VERTEX);
	vec3 dy=dFdy(VERTEX);
	vec3 bump=normalize(dx)*clamp(dFdx(relief)/max(length(dx),.008),-.26,.26);
	bump+=normalize(dy)*clamp(dFdy(relief)/max(length(dy),.008),-.26,.26);
	NORMAL=normalize(NORMAL-bump*close_detail*.56);
	float road_mask=tarmac*(1.-paint)*(1.-slabs);
	vec2 pv=road_photo_uv(metres_world,stone-.5,grain-.5);
	vec2 pdx=dFdx(pv),pdy=dFdy(pv);
	vec3 geom_dx=dFdx(VERTEX),geom_dy=dFdy(VERTEX);
	vec2 world_dx=dFdx(metres_world),world_dy=dFdy(metres_world);
	float road_resolved=road_photo_coverage(world_dx,world_dy)*road_mask;
	bool photo_active=panj_stone_detail && road_photo_ready && road_resolved>.001;
	float dry_rough=.947-grain*.13+joints*.10;
	if(photo_active){
		vec4 measured=road_photo_sample(pv,pdx,pdy,0.);
		tone=road_photo_colour(tone,measured,0.,road_resolved);
		NORMAL=road_photo_normal(NORMAL,geom_dx,geom_dy,pdx,pdy,measured,.44*road_resolved*(1.-wet*.71));
		dry_rough=road_photo_roughness(dry_rough,measured,0.,road_resolved);
	}
	if(panj_stone_detail && (!road_photo_ready || road_mask<.999)){
		vec4 photo=panj_detail_sample(metres_world);
		float mineral_coverage=panj_detail_coverage(metres_world);
		float relief_mix=mix(.25,.68,slabs)*mineral_coverage*(1.-.70*paint)*(road_photo_ready?1.-road_mask:1.);
		// Keep lettering/paint legible but stop pale limestone flooding the
		// whole court with white; no additional light or emission.
		float stone_mask=slabs*(1.-.62*tarmac);
		tone*=mix(1.,.81,stone_mask);
		tone+=vec3(1.,.96,.86)*((photo.r-.50)*.31*relief_mix);
		NORMAL=road_photo_normal(NORMAL,geom_dx,geom_dy,world_dx,world_dy,photo,relief_mix);
	}
	ALBEDO=tone*(1.-wet*.27);
	ROUGHNESS=mix(dry_rough,.492+.12*(1.-mortar),wet);
	SPECULAR=.152+wet*.13;
}

