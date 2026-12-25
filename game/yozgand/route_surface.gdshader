shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://game/yozgand/route_retro.gdshaderinc"
#include "res://game/yozgand/panj_surface_detail.gdshaderinc"
#include "res://game/yozgand/paved_after_rain.gdshaderinc"
#include "res://game/yozgand/pavement_photo.gdshaderinc"
uniform float paint_return_energy : hint_range(0.0, 1.0) = 0.38;
varying float bead_cover;
varying float dielectric_f0;
// Existing 256px three-channel original from the Yozgand street kit. Reuse the
// same GPU resource/mips; no new texture or procedural square white-noise cells.
uniform sampler2D aggregate_tile : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec2 metres;
void vertex(){ metres = (MODEL_MATRIX*vec4(VERTEX,1.)).xz; }
vec3 work_color(vec3 c){return OUTPUT_IS_SRGB ? c : pow(max(c,vec3(.001)),vec3(2.2));}
float dash_integral(float v) {
	float periods = floor(v / 12.0);
	return periods * 3.34 + clamp(v - periods * 12.0 - 0.09, 0.0, 3.34);
}
void fragment(){
 vec2 p=metres;
 // Three stable, rotated UV scales; all filtered with mips at a grazing angle.
 vec3 grain=texture(aggregate_tile,p*.77).rgb;
 vec2 rot=vec2(.867*p.x+.498*p.y,-.498*p.x+.867*p.y);
 vec3 mid=texture(aggregate_tile,rot*.117+vec2(.29,.65)).rgb;
 vec3 land=texture(aggregate_tile,p*.0087+vec2(.46,.23)).rgb;
 float chip=grain.r-.5, grit=grain.g-.5, bed=mid.g-.5, weather=land.g-.5;
 float ax=abs(UV.x), w=max(2.1,COLOR.r*8.);
 // Two tyre tracks per lane, with pale oxidised binder/crown between paths;
 // wheel polish makes a mild longitudinal value change, never black ribbons.
 float ordinate=ax+bed*.19+weather*.18;
 float polish=1.-smoothstep(.11,.46,abs(abs(ordinate-w*.51)-.76));
 float core=(1.-smoothstep(w-.62,w-.07,ax))*polish;
 float repair_field=.60*mid.g+.40*land.g+.08*grit;
 float repair=smoothstep(.563,.626,repair_field);
 float seam=mid.b*smoothstep(.49,.65,land.g)*(1.-.83*repair);
 vec3 asphalt=mix(vec3(.342,.340,.326),vec3(.283,.284,.275),repair);
 // A subtly uneven seal at the measured repaired patch boundary: painted,
 // flush binder only, not a physical trench across this moving vehicle path.
 float patch_aa=clamp(fwidth(repair_field)*.55,.001,.032);
 float tar_lip=1.-smoothstep(.004+patch_aa,.013+patch_aa,abs(repair_field-.599));
 asphalt-=vec3(.026*tar_lip);
 asphalt+=vec3(.36*chip+.10*bed+.12*weather-.027*core-.075*seam);
 // Worn shoulder begins irregularly along the edge. Millimetre-to-centimetre
 // aggregate and silt are represented by texture detail, not geometry or decals.
 float feather=bed*.55+weather*.32+grit*.10;
 float dusty=smoothstep(w-.65,w+.26,ax+feather);
 float edge=smoothstep(w-.06,w+.16,ax+feather);
 vec3 gravel=vec3(.51,.454,.365)+vec3(1.,.95,.83)*(.57*chip+.27*bed+.17*weather+.13*grit);
 asphalt=mix(asphalt,gravel,dusty*.37);
 vec3 result=mix(asphalt,gravel,edge);
 // Soft silt and low dry grass on the sloping verge, not a distant black wall.
 vec3 bank=mix(vec3(.506,.467,.331),vec3(.443,.437,.304),smoothstep(.41,.59,mid.g+weather*.29));
 bank+=vec3(1.,.94,.82)*(.27*chip+.12*weather+.105*bed);
 float verge=smoothstep(w+.78,w+2.75,ax+bed*1.4+weather*1.1);
 result=mix(result,bank,verge);
 vec2 photo_uv=road_photo_uv(p,bed,weather);
 vec2 photo_dx=dFdx(photo_uv),photo_dy=dFdy(photo_uv);
 vec3 geom_dx=dFdx(VERTEX),geom_dy=dFdy(VERTEX);
 vec2 world_dx=dFdx(p),world_dy=dFdy(p);
 float photo_coverage=road_photo_coverage(world_dx,world_dy);
 float photo_strength=photo_coverage*(1.-verge);
 vec4 study=vec4(.5,.5,.5,.9);
 bool photo_active=road_photo_ready && photo_strength>.001;
 if(photo_active){
  study=road_photo_sample(photo_uv,photo_dx,photo_dy,edge);
  result=road_photo_colour(result,study,edge,photo_strength);
 }
 // Existing alignment/station controls paint. Set COLOR.b=1 only where
 // another approved junction/crossing treatment intentionally suppresses it.
 // Footprint coverage keeps a 10.7cm painted dash visible at a grazing
 // angle instead of enlarging it or letting it flicker between pixels.
 float px = clamp(0.5 * fwidth(UV.x), 0.009, 4.0);
 float py = clamp(0.5 * fwidth(UV.y), 0.016, 12.0);
 float line = clamp((UV.x + px + 0.0535) / (2.0 * px), 0.0, 1.0)
	- clamp((UV.x + px - 0.0535) / (2.0 * px), 0.0, 1.0);
 float phase = mod(UV.y, 12.0);
 float dash = (dash_integral(phase + py) - dash_integral(phase - py)) / (2.0 * py);
 float wear = mix(0.74, 0.95, smoothstep(0.36, 0.65, grain.g + bed * 0.24));
 float coverage = line * dash * COLOR.g * (1.0 - COLOR.b);
 if(photo_active)wear*=road_photo_paint_wear(study,photo_strength);
 result = mix(result, vec3(0.747, 0.718, 0.615) + vec3(0.13 * chip), coverage * wear);
 bead_cover = coverage * wear * mix(0.58, 1.0, grain.r);
 float near_coverage=panj_detail_coverage(p);
 float relief=mix(.42,.74,edge)*photo_strength*(1.-coverage*.78);
 vec4 legacy_photo=vec4(.5,.5,.5,.9);
 // Retain the original ground normal on the outer bank and a fallback
 // for material overrides that have not bound the new pack.
 bool legacy_needed=near_coverage>.001 && (!road_photo_ready || verge>.03);
 if(legacy_needed){
  legacy_photo=panj_detail_sample(p);
  float base_relief=mix(.18,.68,edge)*near_coverage*(1.-coverage*.83)*(road_photo_ready?verge:1.);
  result+=vec3(1.,.94,.82)*((legacy_photo.r-.5)*base_relief*.33);
 }
 float wet_relief=1.0;
 // A dry dielectric mineral/binder is not a black mirror. Near-normal F0
 // around .035-.04 is consistent with a transparent binder over aggregate.
 // Wheel-polished binder has a broader but more visible grazing highlight.
 // Real measured grain normals, paint and gravel retain their existing maps.
 float rough=mix(.87-.055*repair,.99,edge);
 float spec=mix(.46+.04*core,.36,edge);
 if(photo_active)rough=road_photo_roughness(rough,study,edge,photo_strength);
 // The wearing course and patches remain diffuse, except for the
 // broad directional lobe of traffic polish. No mirror or emission.
 rough=clamp(rough-.080*core*(1.-edge),.52,.99);
 if(district_pavement_wetness>0.0){
  float allowed=(1.-smoothstep(w-.55,w-.18,ax))*(1.-clamp(coverage,0.,1.));
  float film=rain_paving_film(allowed,mid.g,land.g,mid.r);
  result*=mix(1.,.54,film);
  vec3 optics=rain_paving_optics(film,near_coverage);
  rough=mix(rough,optics.x,film);
  spec=mix(spec,optics.y,film);
  wet_relief=optics.z;
 }
 if(legacy_needed){
  float base_relief=mix(.18,.68,edge)*near_coverage*(1.-coverage*.83)*(road_photo_ready?verge:1.);
  NORMAL=road_photo_normal(NORMAL,geom_dx,geom_dy,world_dx,world_dy,legacy_photo,base_relief*wet_relief);
 }
 if(photo_active)NORMAL=road_photo_normal(NORMAL,geom_dx,geom_dy,photo_dx,photo_dy,study,relief*wet_relief);
 ALBEDO=work_color(clamp(result,vec3(.05),vec3(.9)));
 ROUGHNESS=rough;
 SPECULAR=spec;
 dielectric_f0=0.16 * spec * spec;
}

void light() {
	float n_l = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float n_v = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 halfway = normalize(LIGHT + VIEW + vec3(0.00001));
	float l_h = clamp(dot(LIGHT, halfway), 0.0, 1.0);
	float n_h = clamp(dot(NORMAL, halfway), 0.0, 1.0);
	vec3 incoming = LIGHT_COLOR * (ATTENUATION / PI);
	DIFFUSE_LIGHT += incoming * route_diffuse_gain(n_l, n_v, l_h, ROUGHNESS);
	SPECULAR_LIGHT += incoming * route_ggx(n_l, n_v, n_h, l_h, ROUGHNESS, dielectric_f0) * SPECULAR_AMOUNT;
	// Only real local lights return; sky/DirectionalLight cannot turn this
	// into a near-horizon glow. No EMISSION, extra decal, or extra texture.
	if (!LIGHT_IS_DIRECTIONAL && bead_cover > 0.0) {
		float ret = route_return(dot(LIGHT, VIEW), n_l, 0.008, 0.12);
		SPECULAR_LIGHT += incoming * vec3(0.98, 0.92, 0.79) * (bead_cover * paint_return_energy * ret);
	}
}
