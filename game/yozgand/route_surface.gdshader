shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
uniform vec4 asphalt : source_color = vec4(0.31,0.305,0.285,1.0);
uniform vec4 gravel : source_color = vec4(0.55,0.48,0.365,1.0);
float hash(vec2 p){return fract(sin(dot(p,vec2(31.553,78.233)))*43758.5453);}
float smooth_noise(vec2 p){vec2 i=floor(p);vec2 f=fract(p);f=f*f*(3.-2.*f);return mix(mix(hash(i),hash(i+vec2(1.,0.)),f.x),mix(hash(i+vec2(0.,1.)),hash(i+1.),f.x),f.y);}
void fragment() {
  // UV.x is signed metres from centreline, COLOR.r carries lane half-width / 8.
  float w=max(COLOR.r*8.,2.2), ax=abs(UV.x);
  float m=smooth_noise(vec2(UV.x*.9,UV.y*.095));
  float grain=hash(floor(UV*5.5));
  float nearby=1.-smoothstep(.24,.9,max(fwidth(UV.x),fwidth(UV.y)));
  float edge=smoothstep(w-.13,w+.18,ax+.075*(m-.5));
  float wheel=exp(-pow((abs(ax-w*.54)-w*.18)*2.2,2.));
  vec3 tarmac=asphalt.rgb*(.88+.19*m-.11*wheel+.09*(grain-.5)*nearby);
  vec3 stone=gravel.rgb*(.84+.22*m+.16*(grain-.5)*nearby);
  vec3 albedo=mix(tarmac,stone,edge);
  float vegetation=smoothstep(w+.85,w+2.9,ax+.42*m);
  vec3 berm=mix(vec3(.154,.149,.081),vec3(.197,.18,.112),m)*(.9+.12*m+.11*(grain-.5)*nearby);
  albedo=mix(albedo,berm,vegetation);
  float mark_width=max(.02,fwidth(UV.x)*1.2);
  float stripe=1.-smoothstep(.024,.052+mark_width,ax);
  float dash=smoothstep(.1,.22,mod(UV.y,12.))*(1.-smoothstep(3.55,3.7,mod(UV.y,12.)));
  // Faded paint only on the wider main-road adaptation, not inferred as surveyed.
  albedo=mix(albedo,vec3(.63,.59,.48),stripe*dash*COLOR.g*(.34+.35*m)*nearby);
  ALBEDO=albedo; ROUGHNESS=.94;
}
