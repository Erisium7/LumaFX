#include "GameData.hlsli"
#include "CustomData.hlsli"
#include "Common.hlsli"
#include "RainWetnessCommon.hlsli"
#include "post_processing/bloom/BloomCommon.hlsli"

// Ultra-Fast Standard SVGF 3x3 Edge-Avoiding A-Trous Wavelet Bilateral Filter (steps 1, 2, 4)
// Reads ONLY compact L2-cached half_normal_depth (zero full-res G-Buffer random loads!)
Texture2D<float4> gi_ao_in : register(t50);
Texture2D<float4> moments_in : register(t51);
Texture2D<float4> half_normal_depth : register(t52);
RWTexture2D<float4> gi_ao_out : register(u0);

static const float ATROUS_K3[2] = { 1.0f, 0.5f };

[numthreads(8, 8, 1)]
void CSMain(uint3 thread_id : SV_DispatchThreadID)
{
    uint half_w = max(1u, (uint)screenDimensions.x >> 1);
    uint half_h = max(1u, (uint)screenDimensions.y >> 1);
    if (thread_id.x >= half_w || thread_id.y >= half_h)
    {
        return;
    }

    int2 h_coord = int2(thread_id.xy);
    int2 max_h = int2((int)half_w - 1, (int)half_h - 1);

    float4 center_val = gi_ao_in.Load(int3(h_coord, 0));
    float4 c_hnd = half_normal_depth.Load(int3(h_coord, 0));
    float center_depth = c_hnd.z;
    if (center_depth >= 95.0f || center_depth <= 0.05f)
    {
        gi_ao_out[thread_id.xy] = center_val;
        return;
    }

    float3 center_normal = OctDecodeNormal(c_hnd.xy);
    float center_luma = Luminance(center_val.rgb) + center_val.a * 0.35f;

    float4 mom = moments_in.Load(int3(h_coord, 0));
    float variance = max(0.0f, mom.y - mom.x * mom.x);
    float inv_sigma_l = 1.0f / max(sqrt(variance) * 3.5f, 0.08f);

    int step_size = max(1, (int)round(bloom_upscale_weight_0));
    float max_z_diff = max(center_depth * (0.09f + 0.02f * (float)step_size), 0.14f);
    float inv_depth_phi = 1.0f / max(center_depth * (0.022f + 0.008f * (float)step_size), 0.015f);

    float4 sum = center_val;
    float w_sum = 1.0f;

    [unroll]
    for (int dy = -1; dy <= 1; dy++)
    {
        [unroll]
        for (int dx = -1; dx <= 1; dx++)
        {
            if (dx == 0 && dy == 0)
            {
                continue;
            }

            int2 sc = clamp(h_coord + int2(dx, dy) * step_size, int2(0, 0), max_h);
            float4 s_hnd = half_normal_depth.Load(int3(sc, 0));
            float dz = abs(center_depth - s_hnd.z);
            if (dz > max_z_diff)
            {
                continue;
            }
            float4 s_val = gi_ao_in.Load(int3(sc, 0));

            float3 s_normal = OctDecodeNormal(s_hnd.xy);
            float nd = saturate(dot(center_normal, s_normal));
            float nd2 = nd * nd;
            float nd4 = nd2 * nd2;
            float nd8 = nd4 * nd4;
            float n_w = nd8 * nd8; // fast pow(nd, 16) with 4 muls instead of SFU pow()

            float z_w = exp(-dz * inv_depth_phi);
            float s_luma = Luminance(s_val.rgb) + s_val.a * 0.35f;
            float l_w = exp(-abs(center_luma - s_luma) * inv_sigma_l);

            float k_w = ATROUS_K3[abs(dx)] * ATROUS_K3[abs(dy)];
            float w = k_w * z_w * n_w * l_w;
            sum += s_val * w;
            w_sum += w;
        }
    }

    float4 res = sum / max(w_sum, 1e-5f);
    res.a = saturate(res.a);
    gi_ao_out[thread_id.xy] = res;
}
