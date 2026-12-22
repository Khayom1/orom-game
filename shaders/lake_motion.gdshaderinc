// Shared centimetre-scale visual displacement at the lake/creek boundary.
float swell(vec2 p, float t) {
    float warp_a = dot(p, vec2(0.21, -0.17)) + t * 0.12;
    float warp_b = dot(p, vec2(-0.13, 0.23)) - t * 0.09;
    return (sin(dot(p, vec2(1.6, 1.0)) + t * 0.75 + sin(warp_a) * 0.75) * 0.019 +
            sin(dot(p, vec2(-0.8, 2.4)) + t * 0.97 + sin(warp_b) * 0.85) * 0.011) * breeze;
}
