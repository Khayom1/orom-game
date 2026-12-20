// One lightweight local coverage sample on the two admitted neighborhoods.
// RGB hold separate masks, not aerial imagery, surveyed gardens or crop species.
uniform sampler2D settlement_cover:hint_default_black,filter_linear_mipmap,repeat_disable;
vec3 settlement_soil(vec2 p,vec3 base,float fine,float broad,float pixel){
 vec2 uv;bool panj=p.x>2000.;
 if(panj) uv=(p-vec2(2485.389,5177.518))/vec2(710.);
 else uv=(p-vec2(-850.,-245.))/vec2(870.,1230.);
 if(min(uv.x,uv.y)<=.0||max(uv.x,uv.y)>=1.)return base;
 vec2 local=clamp(uv,vec2(.5/64.,.5/96.),vec2(1.-.5/64.,1.-.5/96.));
 vec3 cover=texture(settlement_cover,vec2((local.x+(panj?1.:0.))*.5,local.y)).rgb;
 vec2 v=panj?vec2(.78,.625):vec2(.92,-.392);
 float rows=(.5+.5*cos(dot(p,v)*5.5+.37*broad));
 float localdetail=(1.-smoothstep(.13,.75,pixel));
 vec3 arable=mix(vec3(.341,.344,.191),vec3(.477,.465,.281),.55*broad+.45*fine);
 arable+=vec3(.041,.047,.014)*(rows-.5)*localdetail;
 vec3 orchard=mix(vec3(.322,.307,.204),vec3(.440,.438,.269),.63*fine+.37*broad);
 vec3 yard=mix(vec3(.474,.428,.343),vec3(.578,.522,.408),.61*broad+.39*fine);
 base=mix(base,arable,cover.r*.79);base=mix(base,orchard,cover.g*.70);
 return mix(base,yard,cover.b*.44);
}
