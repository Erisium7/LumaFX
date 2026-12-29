#include "GameData.hlsli"
#include "CustomData.hlsli"
#include "GBuffer.hlsli"
#include "Common.hlsli"

// Half-Res Temporal Reprojection & Neighborhood Variance Clamping for Hi-Z SSR
Texture2D<float4> ssr_raw : register(t50);
Texture2D<float4> ssr_history : register(t51);
Texture2D<float4> half_normal_depth : register(t52);

RWTexture2D<float4> ssr_curr_out : register(u0);

SamplerState _linear_sampler;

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
    float4 hnd = half_normal_depth.Load(int3(h_coord, 0));
    float curr_depth = hnd.z;
    float roughness = hnd.w;

    float4 c_raw = ssr_raw.Load(int3(h_coord, 0));
    if (curr_depth >= 82.0f || roughness > hiz_ssr_max_roughness)
    {
        ssr_curr_out[thread_id.xy] = float4(0.0f, 0.0f, 0.0f, 0.0f);
        return;
    }

    // 3x3 cross spatial stabilization weighted by depth similarity (softens rough reflections without bleeding across edges)
    float4 n_l = ssr_raw.Load(int3(max(h_coord + int2(-1, 0), int2(0, 0)), 0));
    float4 n_r = ssr_raw.Load(int3(min(h_coord + int2(1, 0), max_h), 0));
    float4 n_u = ssr_raw.Load(int3(max(h_coord + int2(0, -1), int2(0, 0)), 0));
    float4 n_d = ssr_raw.Load(int3(min(h_coord + int2(0, 1), max_h), 0));

    float blur_mix = smoothstep(0.06f, 0.35f, roughness) * 0.45f;
    float4 avg_n = (n_l + n_r + n_u + n_d) * 0.25f;
    float4 curr_est = lerp(c_raw, c_raw * 0.50f + avg_n * 0.50f, blur_mix);

    float4 n_min = min(c_raw, min(min(n_l, n_r), min(n_u, n_d)));
    float4 n_max = max(c_raw, max(max(n_l, n_r), max(n_u, n_d)));

    // Reproject surface pixel to previous frame
    int2 full_coord = min(h_coord * 2, int2(screenDimensions.xy) - 1);
    float dev_depth = _g_buffer_depth.Load(int3(full_coord, 0));
    float3 world_pos = PixelToWorldPosition(full_coord, dev_depth);
    float4 prev_clip = mul(history_view_projection_matrix, float4(world_pos, 1.0f));
    float2 prev_uv = (prev_clip.xy / max(abs(prev_clip.w), 1e-5f)) * float2(0.5f, -0.5f) + 0.5f;

    bool valid = !is_camera_cut && (prev_clip.w > 0.0f) && all(prev_uv > 0.002f) && all(prev_uv < 0.998f);
    float4 final_ssr = curr_est;

    if (valid)
    {
        float4 hist = ssr_history.SampleLevel(_linear_sampler, prev_uv, 0);
        float4 pad = (n_max - n_min) * 0.30f + float4(0.04f, 0.04f, 0.04f, 0.12f);
        hist = clamp(hist, max(0.0f, n_min - pad), n_max + pad);

        // Faster response on mirror puddles (no ghosting), stronger temporal smoothing on rough glossy armor/stone
        float alpha = lerp(0.24f, 0.12f, saturate(roughness / max(hiz_ssr_max_roughness, 0.1f)));
        final_ssr = lerp(hist, curr_est, alpha);
    }

    ssr_curr_out[thread_id.xy] = float4(SafeHdr(final_ssr.rgb), saturate(final_ssr.a));
}
