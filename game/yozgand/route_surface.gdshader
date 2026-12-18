shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Existing 256px three-channel original from the Yozgand street kit. Reuse the
// same GPU resource/mips; no new texture or procedural square white-noise cells.
uniform sampler2D aggregate_tile : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec2 metres;
void vertex(){ metres = VERTEX.xz; }
vec3 work_color(vec3 c){return OUTPUT_IS_SRGB ? c : pow(max(c,vec3(.001)),vec3(2.2));}
void fragment(){
 vec2 p=metres;
 // Three stable, rotated UV scales; all filtered with mips at a grazing angle.
 vec3 grain=texture(aggregate_tile,p*.77).rgb;
 vec2 rot=vec2(.867*p.x+.498*p.y,-.498*p.x+.867*p.y);
 vec3 mid=texture(aggregate_tile,rot*.117+vec2(.29,.65)).rgb;
 vec3 land=texture(aggregate_tile,p*.0087+vec2(.46,.23)).rgb;
 float chip=grain.r-.5, grit=grain.g-.5, bed=mid.g-.5, weather=land.g-.5;
 float ax=abs(UV.x), w=max(2.1,COLOR.r*8.);
 float pixel=max(fwidth(p.x),fwidth(p.y)), close=1.-smoothstep(.08,.50,pixel);
 // Two tyre tracks per lane, with pale oxidised binder/crown between paths;
 // wheel polish makes a mild longitudinal value change, never black ribbons.
 float ordinate=ax+bed*.19+weather*.18;
 float polish=1.-smoothstep(.11,.46,abs(abs(ordinate-w*.51)-.76));
 float core=(1.-smoothstep(w-.62,w-.07,ax))*polish;
 float repair_field=.60*mid.g+.40*land.g+.08*grit;
 float repair=smoothstep(.563,.626,repair_field);
 float seam=mid.b*smoothstep(.49,.65,land.g)*(1.-.83*repair);
 vec3 asphalt=mix(vec3(.325,.326,.313),vec3(.271,.279,.278),repair);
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
 // Existing alignment/station controls paint. Set COLOR.b=1 only where
 // another approved junction/crossing treatment intentionally suppresses it.
 float aw=max(.014,.65*fwidth(UV.x));
 float line=1.-smoothstep(.049-aw,.058+aw,ax);
 float phase=mod(UV.y,12.);
 float fade=.6*fwidth(UV.y)+.035;
 float dash=smoothstep(.09-fade,.09+fade,phase)*(1.-smoothstep(3.43-fade,3.43+fade,phase));
 float paintwear=mix(.75,.95,smoothstep(.36,.65,grain.g+bed*.24));
 result=mix(result,vec3(.747,.718,.615)+vec3(.13*chip),line*dash*COLOR.g*(1.-COLOR.b)*paintwear*(1.-smoothstep(.15,.64,pixel)));
 ALBEDO=work_color(clamp(result,vec3(.05),vec3(.9)));
 ROUGHNESS=mix(.94-.1*repair-.058*core,.99,edge);
 SPECULAR=mix(.23,.10,edge);
}
