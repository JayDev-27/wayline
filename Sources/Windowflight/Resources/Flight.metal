#include <metal_stdlib>
using namespace metal;

struct VertexOutput {
    float4 position [[position]];
    float2 uv;
};

vertex VertexOutput flightVertex(uint id [[vertex_id]]) {
    float2 corner = float2((id << 1) & 2, id & 2);
    return {float4(corner.x * 2.0 - 1.0, 1.0 - corner.y * 2.0, 0.0, 1.0), corner};
}

float2 cover(float2 uv, float targetAspect, float sourceAspect) {
    return (uv - 0.5) * float2(min(targetAspect / sourceAspect, 1.0),
                               min(sourceAspect / targetAspect, 1.0)) + 0.5;
}

float hash(float2 cell) {
    float2 p = fract(cell * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float noise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + float2(1, 0)), f.x),
               mix(hash(i + float2(0, 1)), hash(i + 1.0), f.x), f.y);
}

float snow(float2 uv, float t) {
    const float2 p = uv * float2(53.0, 29.0) + float2(t * 1.8, -t * 2.6);
    const float2 i = floor(p);
    const float random = hash(i);
    const float2 point = float2(0.19 + 0.62 * random, 0.25 + 0.5 * hash(i + 9.0));
    return (1.0 - smoothstep(0.017, 0.054, length(fract(p) - point))) * step(0.46, random);
}

// The asphalt repeats inside its own band. The world above it always samples
// a contiguous photograph, even when the camera changes to the other plate.
float3 movingAsphalt(texture2d<float> photo, sampler textureSampler, float2 position, float turns) {
    constexpr float overlap = 0.21;
    constexpr float period = 1.0 - overlap;
    float x = fract(position.x / period + turns) * period;
    gradient2d footprint(dfdx(position), dfdy(position));
    float3 start = photo.sample(textureSampler, float2(x, position.y), footprint).rgb;
    float3 end = photo.sample(textureSampler, float2(x + period, position.y), footprint).rgb;
    return mix(end, start, smoothstep(0.0, overlap, x));
}

float3 railView(texture2d<float> photo, sampler textureSampler, float2 uv, float aspect, float time) {
    float turns = fract((time + 7.0) / 64.0);
    float width = clamp(aspect / 1.78, 0.34, 1.22) * 0.79;
    float sway = 0.0021 * sin(turns * 251.32741) + 0.0027 * sin(turns * 37.69911);
    float2 seen = float2((uv.x - 0.5) * width + 0.39, 0.038 + uv.y * 0.90 + sway);
    float3 scene = movingAsphalt(photo, textureSampler, seen, turns);
    // Ground-level ballast races past; the shoreline and horizon drift.
    float track = smoothstep(0.80, 0.92, uv.y);
    if (track > 0.0) {
        float3 near = movingAsphalt(photo, textureSampler, seen, turns * 8.0);
        near = mix(near, movingAsphalt(photo, textureSampler, seen - float2(0.009, 0.0),
                                        turns * 8.0), 0.36);
        scene = mix(scene, near, track);
    }
    return scene;
}

float3 roadsidePlate(texture2d<float> photo, sampler textureSampler, float2 view, float aspect,
                     float turns, float age, float roadEdge, bool bike, bool wet) {
    constexpr float roadHeight = 0.79;
    float push = age / 26.0;
    float width = clamp(aspect / 1.78, 0.30, 1.08) * 0.62;
    float pavement = smoothstep(roadHeight + 0.010, roadHeight + 0.068, view.y);
    float verge = smoothstep(0.58, roadHeight, view.y);
    float lateral = (view.x - 0.5) * width + 0.393 + (0.190 + 0.024 * verge) * push;
    float sourceY = view.y + (roadEdge - roadHeight) * smoothstep(0.22, roadHeight, view.y);
    float2 position = float2(lateral, sourceY);
    float3 scene = photo.sample(textureSampler, position).rgb;
    if (pavement > 0.0) {
        float2 road = float2(position.x + (bike ? 0.005 : 0.0025), position.y);
        float speed = turns * (bike ? 13.0 : 9.0);
        float3 moving = movingAsphalt(photo, textureSampler, road, speed);
        moving = mix(moving, movingAsphalt(photo, textureSampler,
                     road - float2(bike ? 0.010 : 0.005, 0.0), speed), 0.42);
        float grain = noise(float2(fract(view.x * 0.71 + turns * (bike ? 89.0 : 61.0)) * 200.0,
                                   view.y * 121.0)) - 0.5;
        float shimmer = noise(float2(fract(view.x * 0.64 + turns * 12.0) * 81.0, view.y * 145.0)) - 0.5;
        moving *= 1.0 + grain * 0.085 + shimmer * (wet ? 0.15 : 0.052);
        scene = mix(scene, moving, pavement);
    }
    return scene;
}

float3 roadsideView(texture2d<float> first, texture2d<float> second, sampler textureSampler, float2 uv,
                    float aspect, float time, float2 edges, bool bike, bool wet) {
    constexpr float halfLoop = 24.0;
    constexpr float crossfade = 1.8;
    float turns = fract((time + 3.0) / (2.0 * halfLoop));
    float angle = (bike ? 0.017 : 0.004) * (0.74 * sin(turns * 25.13274) + 0.26 * sin(turns * 81.68141));
    float vertical = (bike ? 0.006 : 0.0025) * sin(turns * 157.07963);
    float2 head = uv - 0.5;
    float2 view = float2(head.x - angle * head.y, head.y + angle * head.x + vertical) + 0.5;
    float frame = turns * 2.0 * halfLoop;
    bool firstHalf = frame < halfLoop;
    float age = firstHalf ? frame : frame - halfLoop;
    float3 current = firstHalf
        ? roadsidePlate(first, textureSampler, view, aspect, turns, age + crossfade, edges.x, bike, wet)
        : roadsidePlate(second, textureSampler, view, aspect, turns, age + crossfade, edges.y, bike, wet);
    if (age >= crossfade) return current;
    float3 prior = firstHalf
        ? roadsidePlate(second, textureSampler, view, aspect, turns, age + halfLoop + crossfade, edges.y, bike, wet)
        : roadsidePlate(first, textureSampler, view, aspect, turns, age + halfLoop + crossfade, edges.x, bike, wet);
    return mix(prior, current, smoothstep(0.0, crossfade, age));
}

float glassRain(float2 uv, float time) {
    float2 p = float2(uv.x + uv.y * 0.27, uv.y) * float2(73.0, 19.0);
    p += float2(fract(time / 48.0) * 61.0, -fract(time / 48.0) * 29.0);
    float2 cell = floor(p);
    float random = hash(cell);
    float2 shape = abs(fract(p) - float2(0.20 + 0.60 * random, 0.47));
    return (1.0 - smoothstep(0.012, 0.072, shape.x)) * (1.0 - smoothstep(0.04, 0.32, shape.y))
        * smoothstep(0.74, 0.97, random);
}

float2 mirrorPosition(float2 uv) {
    // Coordinates of the reflective glass in the passenger-door foreground.
    float2 inner = uv - float2(0.836, 0.765);
    return float2(inner.x - inner.y * 0.107, inner.y + inner.x * 0.285) / float2(0.057, 0.093);
}

fragment float4 flightFragment(
    VertexOutput in [[stage_in]],
    constant float4* data [[buffer(0)]],
    texture2d<float> world [[texture(0)]],
    texture2d<float> nextWorld [[texture(1)]],
    texture2d<float> foreground [[texture(2)]]
) {
    constexpr sampler imageSampler(filter::linear, mip_filter::linear, address::clamp_to_edge);
    float time = data[0].x;
    float aspect = data[0].y;
    int vehicle = int(data[0].z);
    int leg = int(data[0].w);
    float blend = data[1].x;
    float progress = data[1].y;
    float night = data[1].w;
    float motion = data[2].x;
    float2 uv = in.uv;
    float2 landscape = cover(uv, aspect, float(world.get_width()) / float(world.get_height()));
    float2 offset = float2(0.026 * sin(time * 0.039) + 0.008 * sin(time * 0.093), 0.008 * cos(time * 0.11));
    float angle = sin(time * 0.056) * 0.021;
    float zoom = 0.91 + 0.024 * sin(time * 0.085);
    float perspective = smoothstep(0.43, 1.0, landscape.y);

    if (vehicle == 3) {
        angle += 0.021 * sin(time * 0.26);
        offset.y += 0.014 * sin(time * 0.32);
    } else if (vehicle == 4) {
        offset.y += 0.027 * sin(time * 0.19);
        angle += 0.012 * cos(time * 0.15);
    } else if (leg > 0 && leg != 4) {
        float phaseTravel = pow(sin(progress * 1.5707963), 1.2);
        offset.x += 0.08 * (phaseTravel - 0.5) * (0.2 + perspective);
        if (leg == 2) offset.y += 0.052 * (phaseTravel - 0.5);
        if (leg == 3) offset.y += 0.038 * (phaseTravel - 0.5);
        if (leg == 5) offset.y -= 0.044 * (phaseTravel - 0.5);
        zoom -= 0.06;
    }

    angle *= motion;
    float2 position = (landscape - 0.5) * zoom;
    position = float2(cos(angle) * position.x - sin(angle) * position.y,
                      sin(angle) * position.x + cos(angle) * position.y);
    landscape = position + 0.5 + offset * motion;
    bool isRoad = vehicle == 1 || vehicle == 2;
    bool isRail = vehicle == 5;
    bool wet = data[2].w > 0.5;
    float3 outside = isRoad
        ? roadsideView(world, nextWorld, imageSampler, uv, aspect, time * motion, data[2].yz, vehicle == 2, wet)
        : world.sample(imageSampler, landscape).rgb;
    if (isRail) { outside = railView(world, imageSampler, uv, aspect, time * motion); }
    if (!isRoad && blend > 0.0) {
        float3 next = nextWorld.sample(imageSampler, landscape).rgb;
        outside = mix(outside, next, smoothstep(0.0, 1.0, blend));
    }

    if (vehicle == 0 || vehicle == 4) {
        float2 field = float2(uv.x * 7.0 + time * 0.13, uv.y * 10.0 - time * 0.057);
        float cloud = 0.68 * noise(field) + 0.32 * noise(field * 2.07 + 3.2);
        float mist = (leg == 2 || leg == 3 ? 0.37 : 0.21) * perspective * smoothstep(0.35, 0.78, cloud);
        outside = mix(outside, mix(float3(0.86, 0.77, 0.72), float3(0.50, 0.59, 0.73), uv.x), mist);
        if (vehicle == 4) {
            float flakes = snow(uv, time * motion) + 0.42 * snow(uv * 1.42 + 6.8, time * motion * 0.58);
            outside += float3(0.54, 0.68, 0.89) * flakes * 0.48;
            outside *= 1.0 + 0.073 * sin(uv.x * 8.0 - time * 0.26) * (1.0 - perspective);
        }
    } else if (vehicle == 3) {
        float ripples = noise(float2(uv.x * 17.0 + time * 0.61, uv.y * 38.0 - time * 0.75));
        outside += float3(0.14, 0.19, 0.23) * smoothstep(0.53, 0.86, ripples) * perspective * 0.29;
    }

    float luminance = dot(outside, float3(0.24, 0.62, 0.14));
    float duskGlow = exp(-pow(((isRoad || isRail ? uv.y : landscape.y) - 0.45) * 10.0, 2.0));
    float3 dusk = outside * float3(0.28, 0.47, 0.82) * 0.82
        + luminance * float3(0.14, 0.18, 0.24)
        + duskGlow * float3(0.081, 0.045, 0.06);
    outside = mix(outside, dusk, night);

    if (data[1].z > 0.5) {
        float foregroundAspect = float(foreground.get_width()) / float(foreground.get_height());
        float2 cabinUV = cover(uv, aspect, foregroundAspect);
        if (isRoad) {
            // Keep the sill and visor inside view on both tall and wide displays.
            cabinUV = mix(cabinUV, uv, vehicle == 2 ? 0.88 : 0.76);
        }
        if (isRail) { cabinUV = mix(cabinUV, uv, 0.92); }
        float4 cabin = foreground.sample(imageSampler, cabinUV);
        if (vehicle == 1) {
            float2 lens = mirrorPosition(cabinUV);
            float shape = pow(abs(lens.x), 3.5) + pow(abs(lens.y), 2.9);
            float mirrorMask = 1.0 - smoothstep(0.56, 1.02, shape);
            if (mirrorMask > 0.0) {
                float2 ray = float2(0.50 - lens.x * 0.41, 0.57 + lens.y * 0.36);
                float3 reflection = roadsideView(world, nextWorld, imageSampler, ray, 1.12,
                                                  time * motion, data[2].yz, false, wet);
                float value = dot(reflection, float3(0.24, 0.65, 0.11));
                reflection = mix(reflection, float3(value), 0.26);
                reflection = reflection * float3(0.69, 0.74, 0.79) + 0.038;
                cabin.rgb = mix(cabin.rgb, reflection, mirrorMask * 0.90);
            }
        }
        cabin.rgb *= mix(float3(1.0), float3(0.55, 0.67, 0.92), night);
        if (isRoad) {
            float lit = dot(outside, float3(0.22, 0.65, 0.13));
            cabin.rgb *= 0.94 + 0.12 * lit;
            if (vehicle == 1 && wet) {
                float rain = glassRain(uv, time * motion);
                outside += rain * float3(0.14, 0.16, 0.16);
            }
        }
        outside = mix(outside, cabin.rgb, cabin.a);
    }
    float2 center = uv - 0.5;
    return float4(outside * (1.0 - 0.16 * dot(center, center)), 1.0);
}
