#include "GameData.hlsli"
#include "CustomData.hlsli"
#include "GBuffer.hlsli"
#include "Common.hlsli"
#include "Noise.hlsli"
#include "RainWetnessCommon.hlsli"

// Ultra-Fast Half-Res PCSS Contact-Hardening Soft Shadows for Local Lights (Torches, Campfires, Candles)
// Skips immediately when no real local lights illuminate the pixel! Uses cached Hi-Z depth pyramid!
Texture2D<float2> hiz_mip0 : register(t50);
Texture2D<float2> hiz_mip1 : register(t51);
Texture2D<float4> half_normal_depth : register(t52);

RWTexture2D<float> local_pcss_out : register(u0);

SamplerState _linear_sampler;

#define LPCSS_STEPS 10

float3 ProjectWorldToUvDepth(float3 world_pos)
{
    float4 clip = mul(view_projection_matrix, float4(world_pos, 1.0f));
    float inv_w = 1.0f / max(abs(clip.w), 1e-5f);
    float2 uv = clip.xy * inv_w * float2(0.5f, -0.5f) + 0.5f;
    return float3(uv, clip.w);
}

[numthreads(8, 8, 1)]
void CSMain(uint3 thread_id : SV_DispatchThreadID)
{
    uint half_w = max(1u, (uint)screenDimensions.x >> 1);
    uint half_h = max(1u, (uint)screenDimensions.y >> 1);
    if (thread_id.x >= half_w || thread_id.y >= half_h)
    {
        return;
    }

    uint light_count = min(asuint(unknown01[4].x), 24u);
    [branch]
    if (light_count == 0u || local_pcss_strength <= 0.005f)
    {
        local_pcss_out[thread_id.xy] = 1.0f;
        return;
    }

    float4 hnd = half_normal_depth.Load(int3(thread_id.xy, 0));
    float center_depth = hnd.z;
    [branch]
    if (center_depth >= 42.0f || center_depth <= 0.10f)
    {
        local_pcss_out[thread_id.xy] = 1.0f;
        return;
    }

    int2 full_coord = min(int2(thread_id.xy) * 2, int2(screenDimensions.xy) - 1);
    // Never project unfiltered half-res (2x2 px) local-light raymarch noise onto character faces/skin or close characters!
    uint stencil_bits = _g_buffer_stencil.Load(int3(full_coord, 0)).y;
    if ((stencil_bits & STENCIL_BIT_CHARACTER_HAIR_SKIN) != 0
        || (((stencil_bits & STENCIL_BIT_CHARACTER) != 0) && center_depth < 4.5f))
    {
        local_pcss_out[thread_id.xy] = 1.0f;
        return;
    }

    // In bright exterior direct sunlight, torches contribute minimally -> early-out for max outdoor FPS!
    float4 ao_sh_int = _ao_shadow_interior_mask.Load(int3(full_coord, 0));
    float sun_bright = ao_sh_int.y * ao_sh_int.z * saturate(directional_light_direction.z * 5.0f);
    if (sun_bright > 0.65f)
    {
        local_pcss_out[thread_id.xy] = 1.0f;
        return;
    }

    float dev_depth = _g_buffer_depth.Load(int3(full_coord, 0));
    float3 world_pos = PixelToWorldPosition(full_coord, dev_depth);
    float3 normal_ws = OctDecodeNormal(hnd.xy);

    // Pick top 2 strongest real local lights affecting this pixel (skip artificial character fill lights)
    int best_idx[2] = { -1, -1 };
    float best_w[2] = { 0.0f, 0.0f };

    [loop]
    for (uint i = 0u; i < light_count; i++)
    {
        if (local_lights[i].flags == -2147477504)
        {
            continue;
        }
        float3 to_l = local_lights[i].position - world_pos;
        float dist_sq = dot(to_l, to_l);
        float rad = max(local_lights[i].radius, 0.5f);
        if (dist_sq >= rad * rad || dist_sq < 0.02f)
        {
            continue;
        }
        float inv_d = rsqrt(dist_sq);
        float ndotl = dot(normal_ws, to_l * inv_d);
        if (ndotl <= 0.02f)
        {
            continue;
        }
        float dist = dist_sq * inv_d;
        float atten = saturate(1.0f - dist / rad);
        float w = atten * atten * ndotl * max(Luminance(local_lights[i].color), 0.1f);
        if (w > best_w[0])
        {
            best_w[1] = best_w[0];
            best_idx[1] = best_idx[0];
            best_w[0] = w;
            best_idx[0] = (int)i;
        }
        else if (w > best_w[1])
        {
            best_w[1] = w;
            best_idx[1] = (int)i;
        }
    }

    if (best_idx[0] < 0 || best_w[0] < 0.015f)
    {
        local_pcss_out[thread_id.xy] = 1.0f;
        return;
    }

    float jitter = GetAnimatedBlueNoiseRepeat(int2(thread_id.xy), 32).x;
    float total_w = 0.0f;
    float total_vis = 0.0f;

    [unroll]
    for (int k = 0; k < 2; k++)
    {
        int li = best_idx[k];
        if (li < 0)
        {
            continue;
        }

        float3 light_pos = local_lights[li].position;
        float3 to_l = light_pos - world_pos;
        float dist_to_light = length(to_l);
        float3 l_dir = to_l / max(dist_to_light, 1e-4f);

        // Trace up to min(dist_to_light, 1.8m) with clean bevel-safe normal bias (eliminates stairsteps on tables/pillows!)
        float trace_len = min(dist_to_light * 0.88f, 1.8f);
        float3 start_p = world_pos + normal_ws * (0.048f + center_depth * 0.0045f);

        // PCSS Contact-Hardening: track blocker distance relative to receiver!
        float max_occ = 0.0f;

        [loop]
        for (int s = 0; s < LPCSS_STEPS; s++)
        {
            float f = ((float)s + jitter) * (1.0f / (float)LPCSS_STEPS);
            float t = trace_len * (f * f * 0.65f + f * 0.35f);
            float3 sample_p = start_p + l_dir * t;
            float3 proj = ProjectWorldToUvDepth(sample_p);

            if (proj.z <= 0.08f || any(proj.xy <= 0.003f) || any(proj.xy >= 0.997f))
            {
                break;
            }

            float2 hz = (s < 6)
                ? hiz_mip0.SampleLevel(_linear_sampler, proj.xy, 0)
                : hiz_mip1.SampleLevel(_linear_sampler, proj.xy, 0);
            float scene_d = lerp(hz.x, hz.y, 0.35f);

            float delta = proj.z - scene_d;
            float thickness = 0.085f + t * 0.11f + proj.z * 0.014f;

            if (delta > 0.020f && delta < thickness)
            {
                // PCSS Penumbra Formula: smooth contact-hardening without harsh binary stairsteps!
                float blocker_ratio = saturate(t / max(dist_to_light - t, 0.20f));
                float penumbra_soft = lerp(0.85f, 0.28f, saturate(blocker_ratio * local_pcss_softness * 1.6f));
                float depth_edge = smoothstep(0.020f, 0.075f, delta) * saturate((thickness - delta) / max(thickness * 0.45f, 0.02f));
                float occ = depth_edge * penumbra_soft;
                max_occ = max(max_occ, occ);
            }
        }

        float vis = 1.0f - max_occ;
        total_vis += vis * best_w[k];
        total_w += best_w[k];
    }

    float avg_vis = (total_w > 1e-4f) ? (total_vis / total_w) : 1.0f;
    // Fade cleanly with distance & bright sunlight
    float influence = (1.0f - smoothstep(26.0f, 40.0f, center_depth)) * (1.0f - smoothstep(0.25f, 0.65f, sun_bright));
    float final_shadow = lerp(1.0f, avg_vis, saturate(local_pcss_strength * influence));
    local_pcss_out[thread_id.xy] = saturate(final_shadow);
}
