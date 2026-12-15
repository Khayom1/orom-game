shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;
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
    if (backdrop) {
        if (dot(coverage_edge,coverage_edge)>.000000000001) {
            // Keep render-only walls at loaded/unloaded boundaries only.
            // Sampling2cm across the edge cannot skip another64m cell.
            vec2 side=normalize(coverage_edge)*.02;
            float a=texture(detail_coverage,(p-side-coverage_bounds.xy)/coverage_bounds.zw).r;
            float b=texture(detail_coverage,(p+side-coverage_bounds.xy)/coverage_bounds.zw).r;
            if (abs(a-b)<.5) { discard; }
        } else if (texture(detail_coverage,(p-coverage_bounds.xy)/coverage_bounds.zw).r>.5) {
            discard;
        }
    }
    vec3 noise=texture(field,p*.018).rgb;
    float detail=texture(field,p*.22).g;
    float macro=noise.r*.58+noise.g*.30+detail*.12;
    // Surface wear uses surveyed coverage; no invented physical rut geometry.
    float coverage=clamp(ground_masks.r,0.0,1.0);
    float edge_noise=(detail-.5)*.24+(noise.b-.5)*.12;
    float road=smoothstep(.22,.97,coverage+edge_noise*(1.0-coverage));
    float shoulder=smoothstep(.02,.27,coverage)*(1.0-smoothstep(.55,.94,coverage));
    float rock=max(ground_masks.g,smoothstep(.9,1.0,ground_masks.b)*.25);
    float riverside=1.0-smoothstep(.02,.15,abs(ground_masks.b-.6));
    float pasture=1.0-smoothstep(.04,.17,abs(ground_masks.b-.8));
    vec2 soil_uv=p*.46;
    // Restrained olive/straw hues retain the photographic detail.
    vec3 soil=texture(soil_albedo,soil_uv).rgb;
    float soil_luma=dot(soil,vec3(.2126,.7152,.0722));
    vec3 grass_tint=mix(vec3(.42,.49,.38),vec3(.77,.75,.62),macro);
    grass_tint=mix(grass_tint,grass_tint*vec3(.90,1.0,.92),riverside*.40);
    grass_tint=mix(grass_tint,grass_tint*vec3(1.03,.99,.92),pasture*.32);
    vec3 grass=mix(soil,vec3(soil_luma),.30)*grass_tint;
    vec3 sand=texture(gravel_albedo,p*.263).rgb;
    vec3 gravel=mix(sand,vec3(dot(sand,vec3(.2126,.7152,.0722))),.28)*vec3(.86,.84,.79);
    vec3 stones=texture(rock_albedo,p*.70).rgb;
    vec3 verge=mix(grass,gravel*.72,.35+.20*detail);
    vec3 ground=mix(grass,verge,shoulder);
    ground=mix(ground,gravel*(.87+.24*macro),road);
    ground=mix(ground,stones,rock);
    float wet=clamp(rain_wetness*(.60+.40*macro)+riverside*.09,0.0,1.0);
    float film=wet*smoothstep(.55,.87,macro)*(.4+.6*road);
    ALBEDO=ground*mix(vec3(1.0),vec3(.50,.47,.42),wet);
    NORMAL_MAP=mix(texture(soil_normal,soil_uv).rgb,texture(rock_normal,p*.70).rgb,max(rock,road*.34));
    NORMAL_MAP_DEPTH=mix(.72,.25,max(wet,film));
    ROUGHNESS=mix(.79+texture(soil_roughness,soil_uv).r*.15,.24,max(film,wet*.65));
    SPECULAR=mix(.16,.45,wet);
}
