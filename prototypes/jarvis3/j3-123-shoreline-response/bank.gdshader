shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, fog_disabled;
uniform vec4 dry : source_color;
uniform vec4 wet : source_color;
uniform float level = 0.0;
varying vec3 world;
void vertex() {
    world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
    float damp = 1.0 - smoothstep(0.065, 0.245, world.y - level);
    vec2 p = world.xz;
    float flecks = sin(p.x*39.1+sin(p.y*23.8))*cos(p.y*31.3) * 0.025;
    float patch = sin(p.x*3.9 + p.y*2.9)*sin(p.x*2.05-p.y*3.32)*0.042;
    ALBEDO = mix(dry.rgb,wet.rgb,damp) * (0.93+patch+flecks);
}
