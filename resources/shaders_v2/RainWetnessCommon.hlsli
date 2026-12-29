#ifndef RAIN_WETNESS_COMMON_HLSLI
#define RAIN_WETNESS_COMMON_HLSLI

#include "CustomData.hlsli"

// Compact Octahedral Normal Encoding / Decoding for L2-cached half-res geometry buffer
float2 OctEncodeNormal(float3 n)
{
    n /= max(abs(n.x) + abs(n.y) + abs(n.z), 1e-5f);
    if (n.z < 0.0f)
    {
        float2 s = float2(n.x >= 0.0f ? 1.0f : -1.0f, n.y >= 0.0f ? 1.0f : -1.0f);
        n.xy = (1.0f - abs(n.yx)) * s;
    }
    return n.xy;
}

float3 OctDecodeNormal(float2 f)
{
    float3 n = float3(f.x, f.y, 1.0f - abs(f.x) - abs(f.y));
    if (n.z < 0.0f)
    {
        float2 s = float2(n.x >= 0.0f ? 1.0f : -1.0f, n.y >= 0.0f ? 1.0f : -1.0f);
        n.xy = (1.0f - abs(n.yx)) * s;
    }
    return normalize(n);
}

// Fast 2D hash & smooth value noise for organic puddle shapes (zero texture fetches!)
float RainHash21(float2 p)
{
    p = frac(p * float2(123.34f, 456.21f));
    p += dot(p, p + 45.32f);
    return frac(p.x * p.y);
}

float2 RainHash22(float2 p)
{
    float3 p3 = frac(float3(p.xyx) * float3(0.1031f, 0.1030f, 0.0973f));
    p3 += dot(p3, p3.yzx + 33.33f);
    return frac((p3.xx + p3.yz) * p3.zy);
}

float RainValueNoise2D(float2 p)
{
    float2 i = floor(p);
    float2 f = frac(p);
    float2 u = f * f * (3.0f - 2.0f * f);
    float a = RainHash21(i);
    float b = RainHash21(i + float2(1.0f, 0.0f));
    float c = RainHash21(i + float2(0.0f, 1.0f));
    float d = RainHash21(i + float2(1.0f, 1.0f));
    return lerp(lerp(a, b, u.x), lerp(c, d, u.x), u.y);
}

// Computes organic rain puddle coverage [0..1] on upward-facing exterior ground/cobbles/stone
float ComputeRainPuddleMask(float3 world_pos, float3 normal_ws, float exterior_scale, float wetness)
{
    if (!enable_rain_wetness || wetness <= 0.005f || exterior_scale <= 0.25f)
    {
        return 0.0f;
    }
    float upward = smoothstep(0.84f, 0.96f, normal_ws.z);
    if (upward <= 0.005f)
    {
        return 0.0f;
    }
    // 2-octave world-space puddle basins (~3.5m & ~1.2m scale)
    float n0 = RainValueNoise2D(world_pos.xy * 0.28f);
    float n1 = RainValueNoise2D(world_pos.xy * 0.85f + float2(17.3f, 9.1f));
    float basin = n0 * 0.70f + n1 * 0.30f;

    float threshold = lerp(0.86f, 0.38f, saturate(rain_puddle_coverage * wetness));
    float puddle = smoothstep(threshold, threshold + 0.14f, basin);
    return puddle * upward * smoothstep(0.25f, 0.70f, exterior_scale);
}

// Fast single-cell animated concentric raindrop ripple normal perturbation (XY offset)
float2 EvalRainRippleLayer(float2 uv, float t)
{
    float2 cell = floor(uv);
    float2 local = frac(uv);
    float2 rnd = RainHash22(cell);
    float2 center = 0.20f + 0.60f * rnd;
    float phase = frac(t + rnd.x * 1.37f + rnd.y * 0.73f);

    float2 delta = local - center;
    float dist = length(delta);
    float ring_r = phase * 0.48f;
    float wave = sin((dist - ring_r) * 42.0f) * exp(-abs(dist - ring_r) * 18.0f);
    float fade = (1.0f - phase) * (1.0f - phase) * smoothstep(0.0f, 0.08f, phase) * smoothstep(0.48f, 0.28f, dist);

    float2 dir = delta / max(dist, 1e-4f);
    return dir * (wave * fade);
}

float2 ComputeRainPuddleRippleOffset(float3 world_pos, float dist_to_cam)
{
    if (rain_ripple_intensity <= 0.01f || dist_to_cam > 28.0f)
    {
        return float2(0.0f, 0.0f);
    }
    float dist_fade = 1.0f - smoothstep(12.0f, 28.0f, dist_to_cam);
    float t = game_time * 1.15f;
    float2 r0 = EvalRainRippleLayer(world_pos.xy * 1.85f, t);
    float2 r1 = EvalRainRippleLayer(world_pos.xy * 2.65f + float2(13.7f, 7.3f), t * 1.27f + 0.41f);
    return (r0 + r1 * 0.75f) * (0.14f * rain_ripple_intensity * dist_fade);
}

// Triplanar Animated Rain Streaks running vertically down walls, wood & armor during rain!
float EvalRainStreakPlane(float2 uv, float t)
{
    // Thin vertical columns (high X freq, low Y freq) sliding downward along world -Z
    float col_id = floor(uv.x * 7.5f);
    float col_f = frac(uv.x * 7.5f);
    float rnd = RainHash21(float2(col_id, 19.37f));
    float speed = 0.65f + rnd * 0.75f;
    float y_scroll = uv.y * 0.85f + t * speed + rnd * 17.0f;

    float seg = frac(y_scroll);
    float head = smoothstep(0.0f, 0.14f, seg) * smoothstep(0.92f, 0.22f, seg);
    float wobble = sin(uv.y * 4.5f + rnd * 6.28f) * 0.16f;
    float width = 1.0f - smoothstep(0.05f, 0.24f, abs(col_f - (0.5f + wobble)));
    float active = step(0.42f, RainHash21(float2(col_id, floor(y_scroll))));
    return head * width * active;
}

float ComputeTriplanarRainStreaks(float3 world_pos, float3 normal_ws, float exterior_scale, float wetness, float dist_to_cam)
{
    if (!enable_rain_wetness || !enable_rain_streaks || wetness <= 0.01f || exterior_scale <= 0.25f || dist_to_cam > 36.0f)
    {
        return 0.0f;
    }
    // Only on vertical / steeply sloped surfaces (stone walls, wood huts, Geralt's armor)
    float vert_mask = 1.0f - smoothstep(0.50f, 0.80f, abs(normal_ws.z));
    if (vert_mask <= 0.01f)
    {
        return 0.0f;
    }
    float dist_fade = 1.0f - smoothstep(18.0f, 36.0f, dist_to_cam);
    float t = game_time * 1.15f;

    // Triplanar blend between XZ and YZ vertical projections
    float wx = abs(normal_ws.x);
    float wy = abs(normal_ws.y);
    float w_sum = max(wx + wy, 1e-4f);
    float s_xz = EvalRainStreakPlane(float2(world_pos.x, world_pos.z), t);
    float s_yz = EvalRainStreakPlane(float2(world_pos.y, world_pos.z), t * 1.07f + 0.31f);
    float streak = (s_yz * wx + s_xz * wy) / w_sum;

    return saturate(streak * vert_mask * wetness * rain_streak_strength * dist_fade * smoothstep(0.25f, 0.65f, exterior_scale));
}

#endif
