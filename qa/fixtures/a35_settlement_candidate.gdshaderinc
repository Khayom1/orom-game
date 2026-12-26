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
 if(cover.r>0.){
  vec3 arable=mix(vec3(.341,.344,.191),vec3(.477,.465,.281),.55*broad+.45*fine);
  if(pixel<.75){
   vec2 v=panj?vec2(.78,.625):vec2(.92,-.392);
   float rows=(.5+.5*cos(dot(p,v)*5.5+.37*broad));
   float localdetail=(1.-smoothstep(.13,.75,pixel));
   arable+=vec3(.041,.047,.014)*(rows-.5)*localdetail;
  }
  base=mix(base,arable,cover.r*.79);
 }
 if(cover.g>0.){
  vec3 orchard=mix(vec3(.322,.307,.204),vec3(.440,.438,.269),.63*fine+.37*broad);
  base=mix(base,orchard,cover.g*.70);
 }
 if(cover.b>0.){
  vec3 yard=mix(vec3(.474,.428,.343),vec3(.578,.522,.408),.61*broad+.39*fine);
  base=mix(base,yard,cover.b*.44);
 }
 return base;
}


// R=layout of sealed footways, G=beaten tracks/driveway strips, B=vegetated
// margins. All geometry is derived offline from the existing map and clipped
// outside carriageways, authored civic court and house envelopes. No new draw.
uniform sampler2D frontage_walks:hint_default_black,filter_linear_mipmap,repeat_disable;
vec3 frontage_finish(vec2 p,vec3 base,float aggregate,float body,vec2 dx,vec2 dy){
 bool panj=p.x>2000.;
 vec2 uv=panj?(p-vec2(2476.,5172.))/728.:(p-vec2(-730.,-414.))/1280.;
 if(min(uv.x,uv.y)<=.001||max(uv.x,uv.y)>=.999)return base;
 vec2 d=vec2(.5,1.)/(panj?728.:1280.);
 vec3 cov=textureGrad(frontage_walks,vec2((uv.x+(panj?1.:0.))*.5,uv.y),dx*d,dy*d).rgb;
 float exposure=max(cov.r,max(cov.g,cov.b));
 if(exposure<.004)return base;
 // Local pale grit of a beaten driveway; an open, darker porous verge
 // rather than a single yellow rectangle joining every roof to the lane.
 float mixsoil=clamp(.38+.51*aggregate+.26*(body-.5),0.,1.);
 vec3 weeds=mix(vec3(.235,.285,.127),vec3(.435,.435,.245),mixsoil);
 vec3 track=mix(vec3(.402,.347,.263),vec3(.617,.560,.432),mixsoil);
 base=mix(base,weeds,cov.b*clamp(.60+.90*(body-.33),.36,1.));
 base=mix(base,track,cov.g*.90);
 if(cov.r>.003){
  // Staggered rectangular 60x40cm concrete slabs aligned with local blocks.
  // Metric UVs with a filtered joint: distant walks keep their mean color.
  vec2 along=panj?vec2(.782,-.623):vec2(.920,-.392);
  vec2 across=vec2(-along.y,along.x);
  vec2 q=vec2(dot(p,along)/.60,dot(p,across)/.40);
  vec2 w=abs(vec2(dot(dx,along)/.60,dot(dx,across)/.40))+
         abs(vec2(dot(dy,along)/.60,dot(dy,across)/.40));
  float row=floor(q.y);q.x+=.5*mod(row,2.);
  vec2 tile=floor(q);vec2 f=fract(q);vec2 dist=min(f,1.-f);
  vec2 joint=1.-smoothstep(vec2(.007),vec2(.017)+w*.52,dist);
  float detail=1.-smoothstep(.22,.85,max(w.x,w.y));
  float mortar=max(joint.x,joint.y)*detail;
  float variation=fract(sin(dot(mod(tile,256.),vec2(23.13,97.11)))*4375.8)-.5;
  vec3 slab=mix(vec3(.493,.474,.428),vec3(.671,.648,.573),mixsoil);
  slab+=vec3((.044*variation-.108*mortar)*detail);
  base=mix(base,slab,cov.r*.95);
 }
 return base;
}
