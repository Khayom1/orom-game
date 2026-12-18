shader_type spatial;
render_mode diffuse_burley, specular_disabled, cull_disabled;
uniform vec4 soil : source_color = vec4(.56,.50,.36,1.);
uniform vec4 stubble : source_color = vec4(.63,.58,.39,1.);
uniform vec4 crop : source_color = vec4(.39,.43,.255,1.);
float h(vec2 a){return fract(sin(dot(a,vec2(41.11,17.36)))*48371.837);}
float n(vec2 v){vec2 i=floor(v), q=fract(v);q=q*q*(3.-2.*q);return mix(mix(h(i),h(i+vec2(1.,0.)),q.x),mix(h(i+vec2(0.,1.)),h(i+1.),q.x),q.y);}
void fragment() {
 vec2 p=UV;
 vec2 axis=mat2(vec2(.961,.276),vec2(-.276,.961))*p;
 vec2 patch=axis/vec2(68.,115.)+.09*vec2(n(p*.005),n(p*.006+10.));
 vec2 k=floor(patch);float id=h(k);
 vec2 kedge=(.5-abs(fract(patch)-.5))*vec2(68.,115.);
 float e=smoothstep(.5,2.8,min(kedge.x,kedge.y));
 vec3 field=mix(stubble.rgb,crop.rgb,smoothstep(.22,.86,id));
 float row=sin((axis.x*.84+axis.y*.1)*6.283+id*11.);
 float fade=1.-smoothstep(.23,1.1,fwidth(axis.x));
 ALBEDO=mix(soil.rgb,field,e)*(.91+.16*n(p*.065)+.036*row*fade);
 ROUGHNESS=1.;
}
