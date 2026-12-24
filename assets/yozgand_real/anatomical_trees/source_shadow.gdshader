shader_type spatial;
render_mode cull_disabled,unshaded;
uniform sampler2D source_mask:filter_linear_mipmap,repeat_disable;
uniform vec3 tree_center;
uniform float tree_radius=4.;
uniform float coverage_cutoff=.62;
uniform vec3 sun_world=vec3(-.904655,.406737,.127142);
varying vec2 shadow_uv;
varying vec2 local_photo_uv;
void vertex(){
 vec3 sun_local=normalize(inverse(mat3(MODEL_MATRIX))*sun_world);
 vec3 right=normalize(cross(sun_local,vec3(0.,1.,0.)));
 vec3 up=normalize(cross(right,sun_local));
 float azimuth=mod(atan(sun_local.z,sun_local.x)+TAU,TAU);
 float a=mod(floor(azimuth*16./TAU+.5),16.);
 float e=clamp(floor((degrees(asin(clamp(sun_local.y,-1.,1.)))-16.)/8.+.5),0.,2.);
 float layer=UV2.x;
 float depth=((layer+.5)/3.*2.-1.)*tree_radius;
 VERTEX=tree_center+sun_local*depth+right*(UV.x*2.-1.)*tree_radius+up*(1.-UV.y*2.)*tree_radius;
 local_photo_uv=UV;
 shadow_uv=(vec2(a,e*3.+layer)+clamp(UV,vec2(.0026),vec2(.9974)))/vec2(16.,9.);
}
void fragment(){
 vec2 coverage=texture(source_mask,shadow_uv).rg;
 ALPHA=max(coverage.g,coverage.r);
 ALPHA_SCISSOR_THRESHOLD=coverage_cutoff;
 ALBEDO=vec3(.3);
}
