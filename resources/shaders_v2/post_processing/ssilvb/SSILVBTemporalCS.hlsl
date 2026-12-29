#include "GameData.hlsli"
#include "CustomData.hlsli"
#include "GBuffer.hlsli"
#include "Common.hlsli"

// SVGF Temporal Accumulation for Half-Res SSILVB (GI + VBAO)
Texture2D<float4> raw_gi_ao : register(t50);
Texture2D<float4> history_gi_ao : register(t51);
Texture2D<float4> history_moments : register(t52); // (m1_luma, m2_luma, history_len, prev_scene_depth)

RWTexture2D<float4> accum_gi_ao_out : register(u0);
RWTexture2D<float4> curr_moments_out : register(u1);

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
    int2 full_coord = min(h_coord * 2, int2(screenDimensions.xy) - 1);
    float dev_depth = _g_buffer_depth.Load(int3(full_coord, 0));
    float curr_depth = DeviceToSceneDepth(dev_depth);

    float4 curr_val = raw_gi_ao.Load(int3(h_coord, 0));
    [branch]
    if (curr_depth >= 95.0f || curr_depth <= 0.05f)
    {
        accum_gi_ao_out[thread_id.xy] = float4(0.0f, 0.0f, 0.0f, 1.0f);
        curr_moments_out[thread_id.xy] = float4(0.35f, 0.1225f, 1.0f, curr_depth);
        return;
    }
    float2 center_uv = ThreadIdToTexCoord(thread_id.xy, float2(1.0f / (float)half_w, 1.0f / (float)half_h));

    // Reproject using exact camera + object motion vectors
    float2 cam_vel = ComputeTemporalReprojectionVector(center_uv, dev_depth);
    float2 obj_vel = _g_buffer_velocity.Load(int3(full_coord, 0));
    if (obj_vel.x == 1.0f && obj_vel.y == 1.0f)
    {
        obj_vel = 0.0f;
    }
    float2 prev_uv = center_uv + cam_vel + obj_vel;

    // Depth-weighted 3x3 spatial neighborhood stats so thin planks/boards never smear AO into variance clamp
    float inv_nb_phi = 1.0f / max(curr_depth * 0.045f, 0.035f);
    float4 n_mean = 0.0f;
    float4 n_sq_mean = 0.0f;
    float w_nb = 0.0f;
    [unroll]
    for (int dy = -1; dy <= 1; dy++)
    {
        [unroll]
        for (int dx = -1; dx <= 1; dx++)
        {
            int2 nc = clamp(h_coord + int2(dx, dy), int2(0, 0), int2((int)half_w - 1, (int)half_h - 1));
            float4 s = raw_gi_ao.Load(int3(nc, 0));
            float dw = 1.0f;
            if (dx != 0 || dy != 0)
            {
                int2 n_full = min(nc * 2, int2(screenDimensions.xy) - 1);
                float n_depth = DeviceToSceneDepth(_g_buffer_depth.Load(int3(n_full, 0)));
                dw = exp(-abs(curr_depth - n_depth) * inv_nb_phi);
            }
            n_mean += s * dw;
            n_sq_mean += (s * s) * dw;
            w_nb += dw;
        }
    }
    float inv_w_nb = 1.0f / max(w_nb, 1e-4f);
    n_mean *= inv_w_nb;
    n_sq_mean *= inv_w_nb;
    float4 n_std = sqrt(max(n_sq_mean - n_mean * n_mean, 0.0f));

    bool valid = !is_camera_cut && all(prev_uv > 0.002f) && all(prev_uv < 0.998f);
    float4 hist_val = curr_val;
    float4 hist_mom = float4(0.0f, 0.0f, 0.0f, curr_depth);

    if (valid)
    {
        hist_val = history_gi_ao.SampleLevel(_linear_sampler, prev_uv, 0);
        hist_mom = history_moments.SampleLevel(_linear_sampler, prev_uv, 0);

        float prev_depth = hist_mom.w;
        float rel_depth_diff = abs(curr_depth - prev_depth) / max(curr_depth, 0.25f);
        if (rel_depth_diff > 0.042f || any(isnan(hist_val)) || any(isinf(hist_val)))
        {
            valid = false;
        }
    }

    float hist_len = valid ? min(hist_mom.z + 1.0f, 24.0f) : 1.0f;
    float alpha = max(1.0f / hist_len, 0.055f);

    // Characters & faces without bone motion vectors use faster convergence to eliminate GI/AO noise & trailing
    uint st = _g_buffer_stencil.Load(int3(full_coord, 0)).y;
    if ((st & (STENCIL_BIT_CHARACTER | STENCIL_BIT_CHARACTER_HAIR_SKIN)) != 0)
    {
        alpha = max(alpha, 0.30f);
    }

    // Clamp history gently within expanded neighborhood AABB so moving lights/doors never ghost
    float4 clamp_min = max(0.0f, n_mean - n_std * 2.25f);
    float4 clamp_max = n_mean + n_std * 2.25f;
    float4 clamped_hist = clamp(hist_val, clamp_min, clamp_max);

    float4 blended = valid ? lerp(clamped_hist, curr_val, alpha) : n_mean;
    blended.a = saturate(blended.a);

    // Update temporal luminance moments (m1, m2) for SVGF variance-guided A-Trous denoiser
    float luma = Luminance(blended.rgb) + blended.a * 0.35f;
    float m1 = valid ? lerp(hist_mom.x, luma, alpha) : luma;
    float m2 = valid ? lerp(hist_mom.y, luma * luma, alpha) : (luma * luma);

    accum_gi_ao_out[thread_id.xy] = blended;
    curr_moments_out[thread_id.xy] = float4(m1, m2, hist_len, curr_depth);
}
