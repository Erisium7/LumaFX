#include "GameData.hlsli"
#include "CustomData.hlsli"
#include "GBuffer.hlsli"
#include "Common.hlsli"
#include "FogCommon.hlsli"
#include "RainWetnessCommon.hlsli"

// Full-Resolution 5x5 Joint Depth+Normal Bilateral Denoised Upsample for Local Light PCSS (Torches/Candles)
// Completely eliminates 2x2 half-res noise/stairsteps on tables, pillows & walls while keeping crisp contact edges!
Texture2D<float3> hdr_scene_in : register(t50);
Texture2D<float> local_pcss_half : register(t51);
Texture2D<float4> half_normal_depth : register(t52);
Texture2D<float> _hairworks_mask;
RWTexture2D<float3> hdr_scene_out : register(u0);

[numthreads(8, 8, 1)]
void CSMain(uint3 thread_id : SV_DispatchThreadID)
{
    uint width = (uint)screenDimensions.x;
    uint height = (uint)screenDimensions.y;
    if (thread_id.x >= width || thread_id.y >= height)
    {
        return;
    }

    int2 full_coord = int2(thread_id.xy);
    float3 hdr_col = SafeHdr(hdr_scene_in.Load(int3(full_coord, 0)));

    float dev_depth = _g_buffer_depth.Load(int3(full_coord, 0));
    float center_depth = DeviceToSceneDepth(dev_depth);
    uint stencil_bits = _g_buffer_stencil.Load(int3(full_coord, 0)).y;
    float hw_mask = _hairworks_mask.Load(int3(full_coord, 0));
    [branch]
    if (center_depth >= 42.0f || center_depth <= 0.10f
        || hw_mask > 0.05f
        || (stencil_bits & STENCIL_BIT_CHARACTER_HAIR_SKIN) != 0
        || (((stencil_bits & STENCIL_BIT_CHARACTER) != 0) && center_depth < 4.5f))
    {
        hdr_scene_out[thread_id.xy] = hdr_col;
        return;
    }

    uint half_w = max(1u, width >> 1);
    uint half_h = max(1u, height >> 1);
    int2 max_h = int2((int)half_w - 1, (int)half_h - 1);
    int2 center_h = clamp(full_coord >> 1, int2(0, 0), max_h);
    float3 center_normal = DecompressGBufferNormal(_g_buffer_normal_roughness.Load(int3(full_coord, 0)).xyz);

    float inv_phi = 1.0f / max(center_depth * 0.055f, 0.03f);
    float sh_sum = 0.0f;
    float w_sum = 0.0f;
    float closest_vis = 1.0f;
    float closest_diff = 1e9f;

    static const float gw[3] = { 1.0f, 0.72f, 0.35f };
    [unroll]
    for (int dy = -2; dy <= 2; dy++)
    {
        [unroll]
        for (int dx = -2; dx <= 2; dx++)
        {
            int2 hc = clamp(center_h + int2(dx, dy), int2(0, 0), max_h);
            float4 s_hnd = half_normal_depth.Load(int3(hc, 0));
            float3 s_normal = OctDecodeNormal(s_hnd.xy);
            float d_diff = abs(center_depth - s_hnd.z);
            float s_vis = local_pcss_half.Load(int3(hc, 0));
            if (d_diff < closest_diff)
            {
                closest_diff = d_diff;
                closest_vis = s_vis;
            }
            float spatial_w = gw[abs(dx)] * gw[abs(dy)];
            float depth_w = exp(-d_diff * inv_phi);
            float nd = saturate(dot(center_normal, s_normal));
            float normal_w = nd * nd * nd * nd;
            float w = spatial_w * depth_w * normal_w;
            sh_sum += s_vis * w;
            w_sum += w;
        }
    }

    float max_match = max(center_depth * 0.16f, 0.25f);
    float pcss_vis = (w_sum > 1e-3f)
        ? saturate(sh_sum / w_sum)
        : ((closest_diff <= max_match) ? saturate(closest_vis) : 1.0f);

    float3 world_pos = PixelToWorldPosition(full_coord, dev_depth);
    float fog_vis;
    float3 fog_inscatter;
    ComputeSceneFogExact(world_pos, fog_vis, fog_inscatter);
    float hw_fade = 1.0f - smoothstep(0.01f, 0.05f, hw_mask);
    // Soft, velvety warm ambient floor so candle/torch shadows look natural & smooth
    float shadow_mult = lerp(1.0f, lerp(0.62f, 1.0f, pcss_vis), fog_vis * hw_fade);
    float3 safe_fog_ins = min(fog_inscatter, hdr_col);
    float3 out_col = hdr_col * shadow_mult + safe_fog_ins * (1.0f - shadow_mult);
    hdr_scene_out[thread_id.xy] = max(0.0f, out_col);
}
