// Shared by the sky and lake. Godot Mobile uses linear scene colours here.
uniform sampler2D field : filter_linear_mipmap, repeat_enable;
uniform sampler2D ridges : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 dir_to_sun = vec3(0.65, 0.47, -0.6);
uniform vec4 sky_state = vec4(1.0, 0.0, 0.2, 0.0); // day, twilight, cloud cover, approaching front
uniform vec2 drift = vec2(0.0);
uniform float mist = 0.0;
// Already linear: RGB matches Environment fog scattering; A is weather-only
// exponential opacity at the authored horizon. Zero preserves every clear ray.
uniform vec4 weather_haze = vec4(0.0);

vec2 panorama_uv(vec3 d) {
    return vec2(fract(atan(d.x, -d.z) / TAU + 0.5), acos(clamp(d.y, -1.0, 1.0)) / PI);
}

vec3 landscape_light(vec3 texel) {
    float gray = dot(texel, vec3(0.29, 0.58, 0.13));
    vec3 terrain = mix(texel, vec3(gray), sky_state.z * 0.55);
    terrain *= mix(vec3(0.035, 0.066, 0.13), vec3(1.0, 1.04, 1.11), sky_state.x);
    return terrain * (1.0 - sky_state.z * 0.45);
}

vec3 lake_horizon() {
    vec3 sky = mix(vec3(0.014, 0.031, 0.066), vec3(0.54, 0.68, 0.90), sky_state.x);
    sky = mix(sky, vec3(1.10, 0.46, 0.23), sky_state.y * 0.67);
    return sky * (1.0 - sky_state.z * 0.44);
}

// Original layered alpine atlas. Coverage is geometric, never a brightness key.
// Exactly the same angular samples are used by sky and lake reflections.
vec2 ridge_uv(vec3 ray) {
    vec2 uv = panorama_uv(ray);
    uv.y = (0.34 - ray.y) / 0.358;
    return uv;
}

// Call in uniform control flow. The water's optional distant-horizon path
// calculates this footprint before deciding whether its blend has any weight.
float ridge_reflection_lod(vec2 uv) {
    vec2 dx = dFdx(uv);
    vec2 dy = dFdy(uv);
    dx.x = fract(dx.x + 0.5) - 0.5;
    dy.x = fract(dy.x + 0.5) - 0.5;
    vec2 dimensions = vec2(textureSize(ridges, 0));
    dx *= dimensions;
    dy *= dimensions;
    float footprint = max(dot(dx, dx), dot(dy, dy));
    return clamp(0.5 * log2(max(footprint, 1.0)) + 0.9, 1.25, 9.0);
}

vec4 ridge_sample_lod(vec3 ray, vec2 uv, float lod) {
    vec4 land = textureLod(ridges, vec2(uv.x, clamp(uv.y, 0.001, 0.999)), lod);
    land.a *= 1.0 - smoothstep(0.333, 0.34, ray.y);
    return land;
}

vec4 ridge_sample(vec3 ray, bool reflection) {
    vec2 uv = ridge_uv(ray);
    float lod = 0.0;
    if (reflection) lod = ridge_reflection_lod(uv);
    return ridge_sample_lod(ray, uv, lod);
}

// The blue channel is original uniform grain, not a photograph of stars.
// Read one stable cell seed at its texel centre, then draw a small round light.
// Cube faces avoid the old equirectangular pole stretching/repeated dash field.
// No TIME, derivatives, implicit texture LOD, new texture or catalogue is used.
const float NIGHT_STAR_GRID = 128.0;
const float NIGHT_STAR_THRESHOLD = 0.975;
vec3 night_star_light(vec3 ray, float pixel_angle) {
    vec3 axis = abs(ray);
    vec2 plane;
    int face;
    if (axis.x >= axis.y && axis.x >= axis.z) {
        plane = ray.zy / max(axis.x, 0.0001);
        face = ray.x >= 0.0 ? 0 : 1;
    } else if (axis.y >= axis.z) {
        plane = ray.xz / max(axis.y, 0.0001);
        face = ray.y >= 0.0 ? 2 : 3;
    } else {
        plane = ray.xy / max(axis.z, 0.0001);
        face = ray.z >= 0.0 ? 4 : 5;
    }
    vec2 cell = clamp(floor((plane * 0.5 + 0.5) * NIGHT_STAR_GRID), vec2(0.0), vec2(NIGHT_STAR_GRID - 1.0));
    vec2 seed_uv = (cell + vec2(float(face) * 67.0, float(face) * 137.0) + 0.5) / vec2(textureSize(field, 0));
    float grain = textureLod(field, seed_uv, 0.0).b;
    if (grain < NIGHT_STAR_THRESHOLD) return vec3(0.0);

    // An integer mix gives static within-cell position and magnitude without
    // sampling interpolated noise or recomputing a sine hash every sky pixel.
    uint seed = uint(cell.x) * uint(1973) + uint(cell.y) * uint(9277) + uint(face + 1) * uint(26699);
    seed = (seed ^ (seed >> uint(11))) * uint(1103515245);
    seed = (seed ^ (seed >> uint(15))) * uint(1664525);
    seed = seed ^ (seed >> uint(16));
    vec3 random = vec3(float(seed & uint(1023)), float((seed >> uint(10)) & uint(1023)), float((seed >> uint(20)) & uint(1023))) / 1023.0;
    vec2 centre = ((cell + mix(vec2(0.22), vec2(0.78), random.xy)) / NIGHT_STAR_GRID) * 2.0 - 1.0;
    vec3 star_ray;
    if (face < 2) star_ray = vec3(face == 0 ? 1.0 : -1.0, centre.y, centre.x);
    else if (face < 4) star_ray = vec3(centre.x, face == 2 ? 1.0 : -1.0, centre.y);
    else star_ray = vec3(centre.x, centre.y, face == 4 ? 1.0 : -1.0);
    star_ray = normalize(star_ray);
    vec3 separation = ray - star_ray;
    float radius = mix(0.00032, 0.00070, random.z);
    float variance = radius * radius + max(pixel_angle * pixel_angle, 0.0000000001) * 0.22;
    // Gaussian footprint broadening conserves integrated light approximately:
    // low-resolution stars soften instead of becoming clipped white squares.
    float profile = exp(-1.8 * dot(separation, separation) / variance) * radius * radius / variance;
    float magnitude = 0.08 + 0.48 * pow(random.z, 4.0);
    vec3 tint = mix(vec3(0.76, 0.84, 1.0), vec3(1.0, 0.88, 0.74), random.x * random.x);
    return tint * profile * magnitude;
}

// A west-to-east pressure front occludes the sun before the first drops fall.
// All reads in this body and night_star_light use explicit LOD; no derivatives.
vec3 lit_sky_filtered(vec3 ray, bool reflection, vec4 land, float star_pixel_angle) {
    bool below_horizon = ray.y < 0.0;
    // The background lake mirrors the same ridges. This extends the finite
    // playable water mesh without a flat photographic horizon stripe.
    ray.y = abs(ray.y);
    float day = sky_state.x;
    float dusk = sky_state.y;
    float cover = sky_state.z;
    float y = max(ray.y, 0.0);
    float height = sqrt(min(1.0, y * 1.25));
    vec3 zenith = mix(vec3(0.0016, 0.004, 0.019), vec3(0.042, 0.18, 0.48), day);
    zenith = mix(zenith, vec3(0.086, 0.09, 0.23), dusk * 0.6);
    vec3 horizon = lake_horizon();
    vec3 color = mix(horizon, zenith, height);
    vec3 light_ray = day > 0.16 ? dir_to_sun : -dir_to_sun;
    float cosine = clamp(dot(ray, light_ray), 0.0, 1.0);
    vec3 sunlight = mix(vec3(1.0, 0.90, 0.75), vec3(1.0, 0.38, 0.095), dusk);
    color += sunlight * day * (0.26 * pow(cosine, 7.0) + 0.83 * pow(cosine, 84.0));
    if (!reflection && day < 0.66) {
        color += night_star_light(ray, star_pixel_angle)
                * smoothstep(0.04, 0.3, y) * (1.0 - smoothstep(0.0, 0.66, day));
    }
    vec2 plane = ray.xz / (y + 0.15) * 0.182;
    vec2 noise = textureLod(field, plane - drift, reflection ? 1.7 : 0.0).rg;
    float detail = textureLod(field, plane * 2.3 - drift * 1.41, reflection ? 2.0 : 0.6).g;
    float bulk = noise.r * 0.73 + noise.g * 0.17 + detail * 0.1;
    float edge = 1.0 - smoothstep(0.01, 0.4, abs(sky_state.w - 0.5));
    float bank = cover - edge * ray.x * 0.34;
    float threshold = 0.79 - bank * 0.68;
    float clouds = smoothstep(threshold - 0.09, threshold + 0.105, bulk);
    clouds *= 0.63 + 0.37 * smoothstep(0.0, 0.23, y);
    vec3 cloud_light = mix(vec3(0.021, 0.034, 0.071), vec3(0.95, 0.96, 1.0), day);
    cloud_light *= mix(1.0, 0.33, smoothstep(0.32, 0.98, cover));
    cloud_light *= 1.17 - 0.52 * bulk + 0.28 * noise.g;
    cloud_light += sunlight * dusk * (1.0 - bulk) * max(0.0, dot(ray, dir_to_sun)) * 0.65;
    color = mix(color, cloud_light, clouds * 0.97);
    float disk = smoothstep(0.99982, 0.99994, cosine);
    vec3 orb = mix(vec3(1.45, 1.75, 2.3), sunlight * 10.0, day);
    color += (disk * orb + pow(cosine, 310.0) * orb * 0.07) * (1.0 - clouds);
    vec3 stone = landscape_light(land.rgb);
    stone = mix(stone, stone * vec3(1.23, 0.83, 0.66), dusk * 0.57);
    color = mix(color, stone, land.a);
    if (below_horizon) color *= vec3(0.68, 0.77, 0.82);
    return mix(color, weather_haze.rgb, weather_haze.a);
}

// Keep the existing water/sky interface. The optional distant-water branch
// calls this derivative-free entry with reflection=true and never draws stars.
vec3 lit_sky_prepared(vec3 ray, vec3 texel, bool reflection, vec4 land) {
    return lit_sky_filtered(ray, reflection, land, 0.0);
}

// Mobile stores scene colour in a 10-bit UNORM buffer after multiplying by
// 0.5. Half a stored quantization bin is therefore 1/1023 in scene-linear
// units. Static, zero-centred pixel noise trades large dark bands for bounded
// subpixel grain; it never changes exposure, cloud/fog density or sky colour.
float night_quantization_dither(vec2 pixel) {
    uvec2 at = uvec2(floor(pixel));
    uint seed = at.x * uint(1973) + at.y * uint(9277) + uint(26699);
    seed = (seed ^ (seed >> uint(11))) * uint(1103515245);
    seed = (seed ^ (seed >> uint(15))) * uint(1664525);
    seed = seed ^ (seed >> uint(16));
    return (float(seed & uint(65535)) / 65535.0 - 0.5) * (2.0 / 1023.0);
}

vec3 lit_sky(vec3 ray, vec3 screen_pixel, bool reflection) {
    vec3 folded_ray = vec3(ray.x, abs(ray.y), ray.z);
    float star_pixel_angle = 0.0;
    // reflection and sky_state are uniform at these call sites. Derivatives
    // are evaluated before cube-face/cell branches, never in prepared water.
    if (!reflection && sky_state.x < 0.66) {
        star_pixel_angle = max(length(dFdx(ray)), length(dFdy(ray)));
    }
    vec4 land = ridge_sample(folded_ray, reflection);
    // The reflection/prepared paths, lower hemisphere and all daylight keep
    // their exact old result. Only visible night sky receives the small offset.
    if (!reflection && sky_state.x < 0.18 && ray.y > 0.0) {
        vec3 color = lit_sky_filtered(ray, reflection, land, star_pixel_angle);
        float weight = (1.0 - smoothstep(0.0, 0.18, sky_state.x)) * (1.0 - land.a);
        return color + vec3(night_quantization_dither(screen_pixel.xy) * weight);
    }
    return lit_sky_filtered(ray, reflection, land, star_pixel_angle);
}
