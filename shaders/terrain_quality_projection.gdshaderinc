// Original OROM terrain material helpers. Reuse the existing licensed maps.
// Every gradient is supplied by the caller BEFORE coverage discard/branches.
// Flat ground retains one xz projection; steeper rock blends world planes.
vec3 terrain_quality_weights(vec3 n) {
    float slope=smoothstep(.16,.48,1.0-abs(n.y));
    vec3 weights=abs(n);
    weights*=weights;weights*=weights;
    return mix(vec3(0.0,1.0,0.0),weights/max(dot(weights,vec3(1.0)),.00001),slope);
}

vec4 terrain_quality_sample(sampler2D surface,vec3 p,vec3 dx,vec3 dy,vec3 weights,float scale) {
    if (weights.y==1.0) { return textureGrad(surface,p.xz*scale,dx.xz*scale,dy.xz*scale); }
    vec4 result=vec4(0.0);
    // Exact zero weights skip reads; do not threshold small weights into seams.
    if (weights.y>0.0) { result+=textureGrad(surface,p.xz*scale,dx.xz*scale,dy.xz*scale)*weights.y; }
    if (weights.x>0.0) { result+=textureGrad(surface,p.zy*scale,dx.zy*scale,dy.zy*scale)*weights.x; }
    if (weights.z>0.0) { result+=textureGrad(surface,p.xy*scale,dx.xy*scale,dy.xy*scale)*weights.z; }
    return result;
}

// Godot4.6 requires identical sampler hints for every call to a function.
// The scalar field is linear data; it must not share the source_color helper.
vec4 terrain_quality_field(sampler2D surface,vec3 p,vec3 dx,vec3 dy,vec3 weights,float scale) {
    vec4 result=vec4(0.0);
    if (weights.y>0.0) { result+=textureGrad(surface,p.xz*scale,dx.xz*scale,dy.xz*scale)*weights.y; }
    if (weights.x>0.0) { result+=textureGrad(surface,p.zy*scale,dx.zy*scale,dy.zy*scale)*weights.x; }
    if (weights.z>0.0) { result+=textureGrad(surface,p.xy*scale,dx.xy*scale,dy.xy*scale)*weights.z; }
    return result;
}

vec3 terrain_quality_decode(vec3 encoded) {
    vec2 xy=encoded.rg*2.0-1.0;
    // Godot's compressed normal maps reconstruct blue from RG as well.
    return vec3(xy,sqrt(max(1.0-dot(xy,xy),0.0)));
}

vec3 terrain_quality_normal(sampler2D surface,vec3 p,vec3 dx,vec3 dy,vec3 weights,float scale,vec3 n,mat3 basis) {
    // Keep the original tangent-space sample exactly on shallow surfaces.
    if (weights.y==1.0) { return textureGrad(surface,p.xz*scale,dx.xz*scale,dy.xz*scale).rgb; }
    vec3 world=vec3(0.0);
    if (weights.y>0.0) {
        vec3 bump=terrain_quality_decode(textureGrad(surface,p.xz*scale,dx.xz*scale,dy.xz*scale).rgb);
        world+=normalize(vec3(n.x+bump.x,n.y*bump.z,n.z+bump.y))*weights.y;
    }
    if (weights.x>0.0) {
        vec3 bump=terrain_quality_decode(textureGrad(surface,p.zy*scale,dx.zy*scale,dy.zy*scale).rgb);
        world+=normalize(vec3(n.x*bump.z,n.y+bump.y,n.z+bump.x))*weights.x;
    }
    if (weights.z>0.0) {
        vec3 bump=terrain_quality_decode(textureGrad(surface,p.xy*scale,dx.xy*scale,dy.xy*scale).rgb);
        world+=normalize(vec3(n.x+bump.x,n.y+bump.y,n.z*bump.z))*weights.z;
    }
    return (transpose(basis)*normalize(world))*.5+.5;
}

vec3 terrain_quality_stone_tint(float macro) {
    return mix(vec3(.63,.61,.52),vec3(.83,.81,.74),macro);
}

float terrain_quality_outcrop(vec3 noise,float detail) {
    return smoothstep(.30,.76,noise.b*.66+noise.g*.34+detail*.14);
}

vec3 terrain_quality_gravel(vec3 sample_color,float macro) {
    return mix(sample_color,vec3(dot(sample_color,vec3(.2126,.7152,.0722))),.28)*vec3(.86,.84,.79)*(.87+.24*macro);
}
