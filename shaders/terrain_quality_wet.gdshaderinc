// Porous upland soil, gravel and exposed rock retain grain after rain.
// Inputs reuse existing field/roughness samples: no new texture reads, pass,
// geometry, time dependence or screen-space filtering. The swash/beach water
// film remains the coast material's separate, protected physical response.
// x roughness, y normal depth, z specular, w absorbed moisture.
vec4 terrain_quality_wet_response(float rain, float riverside, float macro,
        float detail, float road, float rock, float slope,
        float dry_roughness, float dry_normal_depth) {
    float wet=clamp(rain*(.60+.40*macro)+riverside*.09,0.0,1.0);
    // Rain darkens porous ground without making a continuous polished sheet.
    // Compacted road patches may hold a thin film; steep faces drain and keep
    // their normal detail. These are material masks, never fake physical ruts.
    float drained=smoothstep(.10,.32,slope);
    float film=wet*road*(1.0-rock)*(1.0-drained)
        *smoothstep(.62,.86,macro)*smoothstep(.42,.73,detail);
    float wet_roughness=mix(.71,.61,road);
    wet_roughness=mix(wet_roughness,.49,rock);
    float roughness=mix(dry_roughness,wet_roughness,wet);
    roughness=mix(roughness,.46,film*.65);
    float grain=mix(.63,.56,road);
    grain=mix(grain,.68,rock);
    float depth=mix(dry_normal_depth,grain,wet);
    float specular=mix(.16,.30,wet);
    return vec4(roughness,depth,specular,wet);
}

vec3 terrain_quality_wet_tint(float wet,float rock) {
    vec3 soaked=mix(vec3(.60,.57,.52),vec3(.53,.51,.47),rock);
    return mix(vec3(1.0),soaked,wet);
}
