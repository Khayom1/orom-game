shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled;
uniform vec3 front_min;
uniform vec3 front_max;
uniform vec3 rear_min;
uniform vec3 rear_max;
uniform vec4 front_uv = vec4(0.,0.,1.,1.);
uniform vec4 rear_uv = vec4(0.,0.,1.,1.);
uniform vec4 base_tint : source_color = vec4(1.);
uniform sampler2D albedo_map : source_color, filter_linear_mipmap;
uniform bool has_texture = false;
uniform bool use_vertex_color = false;
uniform bool far_spatial_only = false;
uniform float beam_strength = 0.;
uniform float rear_strength = 0.;
varying vec3 source_position;
varying vec4 source_color_v;
float inside_box(vec3 p, vec3 a, vec3 b) {
	vec3 lower=step(a,p);vec3 upper=step(p,b);return lower.x*lower.y*lower.z*upper.x*upper.y*upper.z;
}
void vertex() {
	source_position=vec3(abs(VERTEX.x),VERTEX.y,VERTEX.z);
	source_color_v=COLOR;
	// Retain exact source polygon position with sub-millimetre depth bias.
	VERTEX += NORMAL*.0007;
}
void fragment() {
	vec3 c=base_tint.rgb;
	if (has_texture) c*=texture(albedo_map,UV).rgb;
	if (use_vertex_color) c*=source_color_v.rgb;
	float neutral=step(.04,max(c.r,max(c.g,c.b)))*step(.47*c.r,c.b)*step(.60*c.r,c.g);
	float red=step(.07,c.r)*step(1.65*c.g+.015,c.r)*step(1.45*c.b+.015,c.r);
	float uv_mask=step(front_uv.x,UV.x)*step(front_uv.y,UV.y)*step(UV.x,front_uv.z)*step(UV.y,front_uv.w);
	float front=inside_box(source_position,front_min,front_max)*uv_mask*(far_spatial_only?1.:neutral);
	float rear_mask=step(rear_uv.x,UV.x)*step(rear_uv.y,UV.y)*step(UV.x,rear_uv.z)*step(UV.y,rear_uv.w);
	float tail=inside_box(source_position,rear_min,rear_max)*rear_mask*(far_spatial_only?1.:red);
	ALBEDO=vec3(1.,.93,.76)*front*beam_strength+vec3(1.,.035,.02)*tail*rear_strength;
	ALPHA=max(front*step(.001,beam_strength),tail*step(.001,rear_strength));
}
