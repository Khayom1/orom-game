shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;
#include "res://shaders/terrain_quality_projection.gdshaderinc"
#include "res://shaders/terrain_quality_wet.gdshaderinc"
// Vertex masks come from the same surveyed roads and height field as collision:
// R road coverage, G steep rock, B biome code. No road-loop work per fragment.
uniform sampler2D soil_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D soil_roughness : filter_linear_mipmap, repeat_enable;
uniform sampler2D gravel_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D field : filter_linear_mipmap, repeat_enable;
uniform float rain_wetness : hint_range(0.0,1.0) = 0.0;
uniform bool backdrop=false;
uniform sampler2D detail_coverage : filter_nearest, repeat_disable;
uniform vec4 coverage_bounds=vec4(-768.0,-24.0,1536.0,2048.0);
varying vec3 world_position;
varying vec3 ground_masks;
varying vec2 coverage_edge;

void vertex() {
    world_position=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
    ground_masks=COLOR.rgb;
    coverage_edge=UV2;
}

void fragment() {
    vec2 p=world_position.xz;
    vec3 dx=dFdx(world_position);
    vec3 dy=dFdy(world_position);
    if (backdrop) {
        if (dot(coverage_edge,coverage_edge)>.000000000001) {
            // Keep render-only walls at loaded/unloaded boundaries only.
            // Sampling2cm across the edge cannot skip another64m cell.
            vec2 side=normalize(coverage_edge)*.02;
            float a=textureLod(detail_coverage,(p-side-coverage_bounds.xy)/coverage_bounds.zw,0.0).r;
            float b=textureLod(detail_coverage,(p+side-coverage_bounds.xy)/coverage_bounds.zw,0.0).r;
            if (abs(a-b)<.5) { discard; }
        } else if (textureLod(detail_coverage,(p-coverage_bounds.xy)/coverage_bounds.zw,0.0).r>.5) {
            discard;
        }
    }
    // Derivatives stay above divergent discard. Projection/lighting work is
    // needed only for surviving pixels, never for the covered HLOD surface.
    vec3 world_normal=normalize((INV_VIEW_MATRIX*vec4(NORMAL,0.0)).xyz);
    // Only the real exterior curtain needs vertical projection/lighting.
    // Internal LOD skirts hide coarse/fine height differences and must retain
    // their top-surface normal; lighting those as cliffs draws dark cell bands.
    vec2 to_min=abs(p-coverage_bounds.xy);
    vec2 to_max=abs(p-(coverage_bounds.xy+coverage_bounds.zw));
    float outer_distance=min(min(to_min.x,to_min.y),min(to_max.x,to_max.y));
    float wall=0.0;
    // The exterior is a tiny fraction of the actual viewport. Avoid its
    // face/basis work altogether on ordinary ground and internal LOD skirts.
    if (outer_distance<.01) {
        vec3 face=normalize(cross(dx,dy));
        vec3 toward_camera=(INV_VIEW_MATRIX*vec4(VIEW,0.0)).xyz;
        if (dot(face,toward_camera)<0.0) { face=-face; }
        wall=1.0-smoothstep(.01,.05,abs(face.y));
        if (wall>0.0) {
            world_normal=normalize(mix(world_normal,face,wall));
            vec3 tangent=normalize(vec3(world_normal.z,0.0,-world_normal.x));
            NORMAL=(VIEW_MATRIX*vec4(world_normal,0.0)).xyz;
            TANGENT=(VIEW_MATRIX*vec4(tangent,0.0)).xyz;
            BINORMAL=(VIEW_MATRIX*vec4(cross(tangent,world_normal),0.0)).xyz;
        }
    }
    vec3 projection=terrain_quality_weights(world_normal);
    // Same metre-scale variation as the retained upper shore. Vertical walls
    // also vary with height, rather than stretching one xz texel down64m.
    vec3 noise=textureGrad(field,p*.023,dx.xz*.023,dy.xz*.023).rgb;
    float detail=textureGrad(field,p*.24,dx.xz*.24,dy.xz*.24).g;
    if (wall>0.0) {
        vec3 field_projection=mix(vec3(0.0,1.0,0.0),projection,wall);
        noise=terrain_quality_field(field,world_position,dx,dy,field_projection,.023).rgb;
        detail=terrain_quality_field(field,world_position,dx,dy,field_projection,.24).g;
    }
    float macro=noise.r*.63+noise.g*.27+detail*.10;
    // Surface wear uses surveyed coverage; no invented physical rut geometry.
    float coverage=clamp(ground_masks.r,0.0,1.0);
    float edge_noise=(detail-.5)*.24+(noise.b-.5)*.12;
    float road=smoothstep(.22,.97,coverage+edge_noise*(1.0-coverage));
    float shoulder=smoothstep(.02,.27,coverage)*(1.0-smoothstep(.55,.94,coverage));
    float exposed=smoothstep(.16,.34,1.0-world_normal.y)*mix(.27,.76,terrain_quality_outcrop(noise,detail));
    float rock=max(exposed,smoothstep(.9,1.0,ground_masks.b)*.25);
    rock=mix(rock,1.0,wall);
    float riverside=1.0-smoothstep(.02,.15,abs(ground_masks.b-.6));
    float pasture=1.0-smoothstep(.04,.17,abs(ground_masks.b-.8));
    vec2 soil_uv=p*.46;
    // Restrained olive/straw hues retain the photographic detail.
    vec3 soil=textureGrad(soil_albedo,soil_uv,dx.xz*.46,dy.xz*.46).rgb;
    float soil_luma=dot(soil,vec3(.2126,.7152,.0722));
    vec3 grass_tint=mix(vec3(.42,.49,.38),vec3(.77,.75,.62),macro);
    grass_tint=mix(grass_tint,grass_tint*vec3(.90,1.0,.92),riverside*.40);
    grass_tint=mix(grass_tint,grass_tint*vec3(1.03,.99,.92),pasture*.32);
    vec3 grass=mix(soil,vec3(soil_luma),.30)*grass_tint;
    vec3 sand=vec3(0.0);
    if (max(road,shoulder)>0.0) { sand=textureGrad(gravel_albedo,p*.263,dx.xz*.263,dy.xz*.263).rgb; }
    vec3 gravel=mix(sand,vec3(dot(sand,vec3(.2126,.7152,.0722))),.28)*vec3(.86,.84,.79);
    vec3 stones=vec3(0.0);
    if (rock>0.0) { stones=terrain_quality_sample(rock_albedo,world_position,dx,dy,projection,.80).rgb*terrain_quality_stone_tint(macro); }
    vec3 verge=mix(grass,gravel*.72,.35+.20*detail);
    vec3 ground=mix(grass,verge,shoulder);
    ground=mix(ground,gravel*(.87+.24*macro),road);
    ground=mix(ground,stones,rock);
    float dry_roughness=.79+textureGrad(soil_roughness,soil_uv,dx.xz*.46,dy.xz*.46).r*.15;
    vec4 response=terrain_quality_wet_response(rain_wetness,riverside,macro,detail,
        road,rock,1.0-world_normal.y,dry_roughness,.72);
    ALBEDO=ground*terrain_quality_wet_tint(response.w,rock);
    vec3 normal=textureGrad(soil_normal,soil_uv,dx.xz*.46,dy.xz*.46).rgb;
    float rock_normal_weight=max(rock,road*.34);
    if (rock_normal_weight>0.0) {
        vec3 stones_normal;
        if (projection.y==1.0) {
            stones_normal=textureGrad(rock_normal,p*.80,dx.xz*.80,dy.xz*.80).rgb;
        } else {
            // Only a genuinely blended projection needs this world basis.
            mat3 world_basis=mat3(normalize((INV_VIEW_MATRIX*vec4(TANGENT,0.0)).xyz),normalize((INV_VIEW_MATRIX*vec4(BINORMAL,0.0)).xyz),world_normal);
            stones_normal=terrain_quality_normal(rock_normal,world_position,dx,dy,projection,.80,world_normal,world_basis);
        }
        normal=mix(normal,stones_normal,rock_normal_weight);
    }
    NORMAL_MAP=normal;
    NORMAL_MAP_DEPTH=response.y;
    ROUGHNESS=response.x;
    SPECULAR=response.z;
}
