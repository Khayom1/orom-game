// Match game/shore.gd. Positive d is landwards. Both shaders sample the same
// phase, so the wet film left by a wave follows the moving water/land contact.
float coast(float x) {
    return 1.1 + sin(x * 0.47) * 0.58 + sin(x * 1.12) * 0.18 + sin(x * 0.091) * 0.82;
}
float bank_height(vec2 p) {
    float d = p.y - coast(p.x);
    return clamp(d * 0.119 + min(d + 2.5, 0.0) * 0.074, -3.6, 0.82)
        + 0.017 * sin(p.x * 1.7 + p.y * 0.8) + 0.012 * sin(p.x * 0.67 - p.y * 1.65);
}
float swash(vec2 p, float t, float wind) {
    float d = p.y - coast(p.x);
    float crest = t * 1.49 - d * 1.92 + 0.60 * sin(p.x * 0.73 + t * 0.25);
    float runup = sin(crest) + 0.31 * sin(crest * 2.0 - 0.75);
    float set_wave = sin(t * 0.44 - d * 0.83 + p.x * 0.28);
    return (runup * 0.062 + set_wave * 0.029) * (0.67 + wind * 0.65)
        * smoothstep(-5.0, -0.42, d);
}
