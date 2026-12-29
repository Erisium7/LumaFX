#include "GameData.hlsli"
#include "CustomData.hlsli"
#include "GBuffer.hlsli"
#include "Common.hlsli"

// Full-Resolution Depth-Bilateral Upsample from Quarter-Res Volumetric Fog & Tree God-Rays
Texture2D<float3> hdr_scene_in : register(t50);
Texture2D<float4> volfog_denoised : register(t51);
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
    float center_dev_d = _g_buffer_depth.Load(int3(full_coord, 0));
    bool c_is_sky = (center_dev_d * cameraDepthRange.x + cameraDepthRange.y) >= 0.9999f;
    float center_depth = c_is_sky ? 125.0f : min(DeviceToSceneDepth(center_dev_d), 125.0f);

    uint qtr_w = max(1u, width >> 2);
    uint qtr_h = max(1u, height >> 2);
    float2 qtr_pos = (float2(full_coord) + 0.5f) * 0.25f - 0.5f;
    int2 base_q = clamp(int2(floor(qtr_pos)), int2(0, 0), int2((int)qtr_w - 1, (int)qtr_h - 1));
    float2 frac_q = saturate(qtr_pos - float2(base_q));

    float inv_phi = 1.0f / max(center_depth * 0.16f, 0.45f);
    float4 fog_sum = 0.0f;
    float w_sum = 0.0f;
    float4 closest_fog = float4(0.0f, 0.0f, 0.0f, 1.0f);
    float closest_diff = 1e9f;

    [unroll]
    for (int dy = 0; dy <= 1; dy++)
    {
        [unroll]
        for (int dx = 0; dx <= 1; dx++)
        {
            int2 qc = min(base_q + int2(dx, dy), int2((int)qtr_w - 1, (int)qtr_h - 1));
            int2 s_full = min(qc * 4 + int2(1, 1), int2((int)width - 1, (int)height - 1));
            float s_dev_d = _g_buffer_depth.Load(int3(s_full, 0));
            bool s_is_sky = (s_dev_d * cameraDepthRange.x + cameraDepthRange.y) >= 0.9999f;
            float s_depth = s_is_sky ? 125.0f : min(DeviceToSceneDepth(s_dev_d), 125.0f);

            float d_diff = abs(center_depth - s_depth);
            float4 s_fog = volfog_denoised.Load(int3(qc, 0));
            if (d_diff < closest_diff)
            {
                closest_diff = d_diff;
                closest_fog = s_fog;
            }

            float bil_w = ((dx == 0) ? (1.0f - frac_q.x) : frac_q.x) * ((dy == 0) ? (1.0f - frac_q.y) : frac_q.y);
            float depth_w = exp(-d_diff * inv_phi);
            float w = bil_w * depth_w;

            fog_sum += s_fog * w;
            w_sum += w;
        }
    }

    // Graceful nearest-depth fallback prevents dark cutout rings/halos around thin tree branches & hill silhouettes!
    float4 fog = (w_sum > 0.02f) ? (fog_sum / w_sum) : closest_fog;
    float3 out_col = hdr_col * saturate(fog.a) + max(fog.rgb, 0.0f);
    hdr_scene_out[thread_id.xy] = max(0.0f, out_col);
}
