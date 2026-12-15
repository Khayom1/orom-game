shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/shore.gdshaderinc"
#include "res://shaders/terrain_quality_projection.gdshaderinc"
#include "res://shaders/terrain_quality_wet.gdshaderinc"
uniform sampler2D soil_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D soil_roughness : filter_linear_mipmap, repeat_enable;
uniform sampler2D sand : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D coarse : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D field : filter_linear_mipmap, repeat_enable;
uniform float rain_wetness = 0.0;
uniform float clock_seconds = 0.0;
uniform float breeze = 0.55;
uniform vec2 village_center = vec2(0.0,154.0);
uniform vec3 village_road = vec3(28.0,10.0,2.8);
uniform vec2 village_approach = vec2(76.0,116.0);
varying vec3 world_position;
varying float steepness;

void vertex() {
    world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    steepness = 1.0 - NORMAL.y;
}

void fragment() {
    vec2 p = world_position.xz;
    // Derivatives precede all material branches. Protected low shore/paths
    // retain their exact original projection; only exposed upper banks blend.
    vec3 dx=dFdx(world_position);
    vec3 dy=dFdy(world_position);
    vec3 world_normal=normalize((INV_VIEW_MATRIX*vec4(NORMAL,0.0)).xyz);
    mat3 world_basis=mat3(normalize((INV_VIEW_MATRIX*vec4(TANGENT,0.0)).xyz),normalize((INV_VIEW_MATRIX*vec4(BINORMAL,0.0)).xyz),world_normal);
    vec3 noise = texture(field, p * 0.023).rgb;
    float fleck = texture(field, p * 0.24).g;
    float macro = noise.r * 0.63 + noise.g * 0.27 + fleck * 0.10;
    float d = p.y - coast(p.x);
    float beach = 1.0 - smoothstep(5.85, 8.18, d + (macro - 0.5) * 4.1);
    float road_d = abs(length(vec2(max(abs(p.x) - 62.0, 0.0), p.y - 44.5)) - 32.0);
    float village_loop = abs(length(vec2(p.x-village_center.x,max(abs(p.y-village_center.y)-village_road.x,0.0)))-village_road.y);
    float village_link = length(vec2(p.x,p.y-clamp(p.y,village_approach.x,village_approach.y)));
    float north_exit=length(vec2(p.x,p.y-clamp(p.y,194.0,216.0)));
    road_d = min(road_d,min(north_exit,min(village_loop,village_link)));
    float north_join=smoothstep(198.0,216.0,p.y)*(1.0-smoothstep(5.0,9.0,abs(p.x)));
    float road = 1.0 - smoothstep(2.35, 3.25, road_d + noise.g * 0.55 - 0.26);
    float north_shoulder=0.0;
    if (north_join>0.0) {
        // The existing straight valley exit has a surveyed3.3m half-width.
        // Match its rural coverage/edge wear within the existing18m join;
        // this is shading only and does not move the road or its collision.
        float coverage=1.0-smoothstep(3.1,4.5,abs(p.x));
        float edge_noise=(fleck-.5)*.24+(noise.b-.5)*.12;
        float rural_road=smoothstep(.22,.97,coverage+edge_noise*(1.0-coverage));
        road=mix(road,rural_road,north_join);
        north_shoulder=smoothstep(.02,.27,coverage)*(1.0-smoothstep(.55,.94,coverage));
    }
    float rut = 1.0 - smoothstep(0.12, 0.39, abs(road_d - 0.91) + (noise.r - 0.5) * 0.28);
    float path = 1.0 - smoothstep(0.36, 1.64, abs(p.x - sin(p.y * 0.22) * 2.0) + noise.g * 0.47);
    path *= smoothstep(4.5, 9.0, p.y) * (1.0 - smoothstep(14.0, 18.5, p.y));
    float path_width = abs(mod(p.x, 10.0) - 5.0);
    float approaches = (1.0 - smoothstep(0.58, 1.22, path_width + noise.g * 0.37)) *
        smoothstep(11.0, 13.0, p.y) * (1.0 - smoothstep(16.0, 19.0, p.y)) * (1.0 - step(15.1, abs(p.x + 5.0)));
    float track = max(road, max(path, approaches));
    vec2 soil_uv = p * 0.46;
    vec3 soil = texture(soil_albedo, soil_uv).rgb;
    vec3 grass = soil * mix(vec3(0.37, 0.59, 0.40), vec3(0.92, 0.89, 0.64), macro);
    // The old rim used the bright beach palette and an almost uniform gravel
    // coat. Give only the upper banks the same restrained olive/straw family
    // as the adjoining rural ground. Coast, cabin pads and tyre paths keep
    // their existing material; no height/collision or lighting changes.
    float upland = smoothstep(4.5, 9.5, world_position.y) * (1.0 - track);
    float soil_luma = dot(soil, vec3(0.2126, 0.7152, 0.0722));
    vec3 hill_grass = mix(soil, vec3(soil_luma), 0.30) *
        mix(vec3(0.42, 0.49, 0.38), vec3(0.77, 0.75, 0.62), macro);
    grass = mix(grass, hill_grass, upland);
    vec3 grit = texture(coarse, p * 0.263).rgb;
    vec3 fine = texture(sand, p * 0.37 + noise.rg * 0.017).rgb;
    float pebbles = smoothstep(0.49, 0.74, macro + 0.12 * fleck) * (1.0 - smoothstep(0.8, 3.4, abs(d - 1.85)));
    // Reuse already sampled noise channels for coherent exposed
    // pockets. No extra texture fetches, draw calls or texture memory.
    float outcrop = terrain_quality_outcrop(noise,fleck);
    float bank_gravel = mix(0.71, mix(0.27, 0.76, outcrop), upland);
    pebbles = max(pebbles * beach, smoothstep(0.16, 0.34, steepness) * bank_gravel);
    vec2 gravel_uv = p * 0.80;
    vec3 projection=mix(vec3(0.0,1.0,0.0),terrain_quality_weights(world_normal),upland);
    // Preserve the original implicit sample on protected shore/road pixels.
    // An explicit gradient is not bit-identical under anisotropic filtering.
    vec3 stones = texture(stone,gravel_uv).rgb;
    if (projection.y<1.0) { stones=terrain_quality_sample(stone,world_position,dx,dy,projection,.80).rgb; }
    vec3 hill_stones = stones * terrain_quality_stone_tint(macro);
    stones = mix(stones, hill_stones, upland);
    vec3 gold = mix(fine * vec3(1.06, 0.95, 0.80), grit * vec3(1.43, 1.28, 1.08), smoothstep(0.24, 0.83, macro) * 0.8);
    vec3 ground = mix(grass, gold, beach);
    vec3 dirt = mix(grit * vec3(1.11, 0.94, 0.76), fine * vec3(0.68, 0.60, 0.50), rut * 0.62 + 0.06);
    ground = mix(ground, dirt * (0.92 + 0.21 * macro), track);
    // Join the existing north exit to the district's gravel in the last18m.
    // Reuse the sampled grit; original beach/cabin/loop-road pixels stay put.
    if (north_join>0.0) {
        // The road shoulder shares the same soil/gravel mix as the loaded
        // rural mesh, so the seam is not merely a matching road centreline.
        vec3 rural_gravel=mix(grit,vec3(dot(grit,vec3(.2126,.7152,.0722))),.28)*vec3(.86,.84,.79);
        vec3 rural_verge=mix(hill_grass,rural_gravel*.72,.35+.20*fleck);
        vec3 joined_ground=mix(hill_grass,rural_verge,north_shoulder);
        joined_ground=mix(joined_ground,terrain_quality_gravel(grit,macro),road);
        ground=mix(ground,joined_ground,north_join);
    }
    ground = mix(ground, stones, pebbles);
    float height = world_position.y;
    float runup = swash(p, clock_seconds, breeze);
    float damp = 1.0 - smoothstep(0.105, 0.32, height + 0.14 * (macro - 0.5) - 0.022 * fleck);
    float film = 1.0 - smoothstep(0.024, 0.125, height - max(runup, swash(p, clock_seconds - 0.76, breeze)) * 0.77);
    float wet = max(damp * 0.87, rain_wetness * (0.55 + macro * 0.45));
    float glaze = max(film, rain_wetness * smoothstep(0.52, 0.85, macro + rut * 0.17));
    ALBEDO = ground * mix(vec3(1.0), vec3(0.42, 0.39, 0.34), wet);
    vec3 n = mix(texture(soil_normal, soil_uv).rgb, texture(sand_normal, p * 0.37).rgb, max(beach, track));
    vec3 rock_n=texture(stone_normal,gravel_uv).rgb;
    if (projection.y<1.0) { rock_n=terrain_quality_normal(stone_normal,world_position,dx,dy,projection,.80,world_normal,world_basis); }
    n=mix(n,mix(texture(soil_normal,soil_uv).rgb,rock_n,track*.34),north_join);
    NORMAL_MAP = mix(n,rock_n,pebbles);
    NORMAL_MAP_DEPTH = mix(0.82, 0.26, max(wet, glaze)) + pebbles * 0.27;
    float roughness_sample=texture(soil_roughness,soil_uv).r;
    ROUGHNESS = mix(0.78 + roughness_sample * 0.17, 0.21, max(glaze, wet * 0.58));
    SPECULAR = mix(0.16, 0.48, max(glaze, wet));
    // Only upland ground and the already assigned north-road join share the
    // porous rural response. Protected beach/swash/cabin/loop-road pixels keep
    // their original material, including the actual thin water film.
    float material_join=max(upland,north_join);
    if (material_join>0.0) {
        float dry_roughness=mix(.78+roughness_sample*.17,.79+roughness_sample*.15,north_join);
        float dry_depth=mix(.82+pebbles*.27,.72,north_join);
        vec4 response=terrain_quality_wet_response(rain_wetness,0.0,macro,fleck,
            track,pebbles,1.0-world_normal.y,dry_roughness,dry_depth);
        ALBEDO=mix(ALBEDO,ground*terrain_quality_wet_tint(response.w,pebbles),material_join);
        NORMAL_MAP_DEPTH=mix(NORMAL_MAP_DEPTH,response.y,material_join);
        ROUGHNESS=mix(ROUGHNESS,response.x,material_join);
        SPECULAR=mix(SPECULAR,response.z,material_join);
    }
}
