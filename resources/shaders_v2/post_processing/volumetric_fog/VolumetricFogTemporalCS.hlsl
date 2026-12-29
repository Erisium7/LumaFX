#include "GameData.hlsli"
#include "CustomData.hlsli"
#include "GBuffer.hlsli"
#include "Common.hlsli"

// Quarter-Res Temporal Reprojection with Tight Depth & Neighborhood Clamping (zero floating ghost smudges!)
Texture2D<float4> volfog_raw : register(t50);
Texture2D<float4> volfog_history : register(t51);
Texture2D<float> volfog_prev_depth : register(t52);

RWTexture2D<float4> volfog_curr_out : register(u0);
RWTexture2D<float> volfog_curr_depth_out : register(u1);

SamplerState _linear_sampler;

[numthreads(8, 8, 1)]
void CSMain(uint3 thread_id : SV_DispatchThreadID)
{
    uint qtr_w = max(1u, (uint)screenDimensions.x >> 2);
    uint qtr_h = max(1u, (uint)screenDimensions.y >> 2);
    if (thread_id.x >= qtr_w || thread_id.y >= qtr_h)
    {
        return;
    }

    int2 q_coord = int2(thread_id.xy);
    int2 max_q = int2((int)qtr_w - 1, (int)qtr_h - 1);
    int2 full_coord = min(q_coord * 4 + int2(1, 1), int2(screenDimensions.xy) - 1);

    float dev_depth = _g_buffer_depth.Load(int3(full_coord, 0));
    float inv_d = dev_depth * cameraDepthRange.x + cameraDepthRange.y;
    bool is_sky = (inv_d >= 0.9999f);
    float curr_depth = is_sky ? 125.0f : min(DeviceToSceneDepth(dev_depth), 125.0f);

    float4 c_raw = volfog_raw.Load(int3(q_coord, 0));
    float4 n_l = volfog_raw.Load(int3(max(q_coord + int2(-1, 0), int2(0, 0)), 0));
    float4 n_r = volfog_raw.Load(int3(min(q_coord + int2(1, 0), max_q), 0));
    float4 n_u = volfog_raw.Load(int3(max(q_coord + int2(0, -1), int2(0, 0)), 0));
    float4 n_d = volfog_raw.Load(int3(min(q_coord + int2(0, 1), max_q), 0));

    float4 smooth_raw = c_raw * 0.44f + (n_l + n_r + n_u + n_d) * 0.14f;
    float4 n_min = min(c_raw, min(min(n_l, n_r), min(n_u, n_d)));
    float4 n_max = max(c_raw, max(max(n_l, n_r), max(n_u, n_d)));

    float2 uv = ThreadIdToTexCoord(thread_id.xy, float2(1.0f / (float)qtr_w, 1.0f / (float)qtr_h));
    float3 ndc = float3(uv * float2(2.0f, -2.0f) + float2(-1.0f, 1.0f), max(dev_depth, 1e-5f));
    float3 world_pos = NdcToWorldPosition(ndc);
    float4 prev_clip = mul(history_view_projection_matrix, float4(world_pos, 1.0f));
    float2 prev_uv = (prev_clip.xy / max(abs(prev_clip.w), 1e-5f)) * float2(0.5f, -0.5f) + 0.5f;

    bool valid = !is_camera_cut && (prev_clip.w > 0.0f) && all(prev_uv > 0.002f) && all(prev_uv < 0.998f);
    float4 final_fog = smooth_raw;

    if (valid)
    {
        float prev_d = volfog_prev_depth.SampleLevel(_linear_sampler, prev_uv, 0);
        float rel_diff = abs(curr_depth - prev_d) / max(curr_depth, 1.0f);
        // Tight depth check + tight AABB clamp eliminates dark ghost blotches from moving branches/birds/characters
        if (rel_diff < 0.09f)
        {
            float4 hist = volfog_history.SampleLevel(_linear_sampler, prev_uv, 0);
            float4 pad = (n_max - n_min) * 0.14f + float4(0.008f, 0.008f, 0.008f, 0.02f);
            hist = clamp(hist, max(0.0f, n_min - pad), n_max + pad);
            final_fog = lerp(hist, smooth_raw, 0.18f);
        }
    }

    volfog_curr_out[thread_id.xy] = float4(SafeHdr(final_fog.rgb), saturate(final_fog.a));
    volfog_curr_depth_out[thread_id.xy] = curr_depth;
}
