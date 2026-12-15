shader_type spatial;
// A lit, rough impression receives the same night/sun/shadow illumination as
// its sand. There is no unshaded rim, emission, underside or floating plane.
render_mode depth_draw_never, cull_back;
uniform float elapsed;
uniform float rain;
uniform sampler2D surface_vertices : filter_nearest, repeat_disable;
varying float fade;
varying float side;

void vertex() {
    ivec2 cell = ivec2(round(UV * vec2(2.0,4.0)));
    int row = INSTANCE_ID * 5;
    VERTEX = texelFetch(surface_vertices,ivec2(cell.x,row+cell.y),0).rgb;
    vec3 across = texelFetch(surface_vertices,ivec2(min(cell.x+1,2),row+cell.y),0).rgb -
        texelFetch(surface_vertices,ivec2(max(cell.x-1,0),row+cell.y),0).rgb;
    vec3 along = texelFetch(surface_vertices,ivec2(cell.x,row+min(cell.y+1,4)),0).rgb -
        texelFetch(surface_vertices,ivec2(cell.x,row+max(cell.y-1,0)),0).rgb;
    vec3 surface_normal = cross(along,across);
    NORMAL = dot(surface_normal,surface_normal)>0.000000001 ? normalize(surface_normal) : vec3(0.0,1.0,0.0);
    float age = max(0.0, elapsed - INSTANCE_CUSTOM.x);
    fade = INSTANCE_CUSTOM.z * (1.0 - smoothstep(1.5, INSTANCE_CUSTOM.y, age));
    side = INSTANCE_CUSTOM.w;
}

void fragment() {
    vec2 p = UV * 2.0 - 1.0;
    p.x *= side;
    float toe = length((p - vec2(0.0, -0.30)) * vec2(1.29, 1.75));
    float heel = length((p - vec2(-0.10, 0.52)) * vec2(1.65, 2.97));
    float waist = length((p - vec2(-0.32, 0.13)) * vec2(2.67, 2.18));
    float dist = min(min(toe, heel), waist);
    float grooves = smoothstep(0.10, 0.68, cos((p.y + abs(p.x) * 0.125) * 39.0));
    float print_mask = (1.0 - smoothstep(0.70, 1.13, dist)) * (0.89 - 0.38 * grooves);
    float rim = smoothstep(0.79, 1.02, dist) * (1.0 - smoothstep(1.02, 1.19, dist));
    ALBEDO = mix(vec3(0.075, 0.052, 0.031), vec3(0.15, 0.10, 0.058), rim);
    ROUGHNESS = 0.98;
    SPECULAR = 0.0;
    ALPHA = fade * (0.62 * print_mask + 0.12 * rim) * (1.0 - rain * 0.54);
}
