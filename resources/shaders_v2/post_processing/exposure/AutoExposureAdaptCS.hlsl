#include "CustomData.hlsli"
#include "Common.hlsli"

// Single-Group Trimmed Histogram Average + Asymmetric Human Eye Adaptation (cave <-> sunlight)
Texture2D<uint> histogram_in : register(t50);
Texture2D<float> prev_adapted_in : register(t51);
RWTexture2D<float> curr_adapted_out : register(u0);

groupshared uint gs_counts[64];

static const float AE_MIN_LOG_LUMA = -8.0f;
static const float AE_MAX_LOG_LUMA =  6.0f;

[numthreads(64, 1, 1)]
void CSMain(uint group_idx : SV_GroupIndex)
{
    gs_counts[group_idx] = histogram_in.Load(int3((int)group_idx, 0, 0));
    GroupMemoryBarrierWithGroupSync();

    if (group_idx != 0u)
    {
        return;
    }

    // Total weight across all 64 bins
    float total_weight = 0.0f;
    [unroll]
    for (uint i = 0u; i < 64u; i++)
    {
        total_weight += (float)gs_counts[i];
    }

    float target_luma = 0.18f;
    if (total_weight > 1.0f)
    {
        // Trim bottom 12% (pitch-black pixels) and top 8% (isolated sun/firefly spikes) -> rock-steady exposure!
        float low_cut = total_weight * 0.12f;
        float high_cut = total_weight * 0.92f;
        float running = 0.0f;
        float log_sum = 0.0f;
        float w_sum = 0.0f;

        [loop]
        for (uint b = 0u; b < 64u; b++)
        {
            float c = (float)gs_counts[b];
            float next_r = running + c;
            float overlap_lo = max(running, low_cut);
            float overlap_hi = min(next_r, high_cut);
            float kept = max(0.0f, overlap_hi - overlap_lo);
            if (kept > 0.0f)
            {
                float bin_log = lerp(AE_MIN_LOG_LUMA, AE_MAX_LOG_LUMA, ((float)b + 0.5f) / 64.0f);
                log_sum += bin_log * kept;
                w_sum += kept;
            }
            running = next_r;
        }

        if (w_sum > 0.5f)
        {
            target_luma = exp2(log_sum / w_sum);
        }
    }

    target_luma = clamp(target_luma, 0.008f, 12.0f);

    float prev_luma = prev_adapted_in.Load(int3(0, 0, 0));
    if (prev_luma <= 1e-5f || isnan(prev_luma) || isinf(prev_luma) || is_camera_cut)
    {
        curr_adapted_out[uint2(0, 0)] = target_luma;
        return;
    }

    float dt = clamp(frame_time_seconds, 0.001f, 0.10f);
    // Real human eye adaptation: adapts faster when stepping into bright sunlight, slower into dark caves!
    float speed = (target_luma > prev_luma)
        ? clamp(auto_exposure_speed_up, 0.2f, 6.0f)
        : clamp(auto_exposure_speed_down, 0.1f, 4.0f);

    // Adapt smoothly in perceptual log2 space so transitions feel completely linear to the human eye
    float prev_log = log2(max(prev_luma, 1e-4f));
    float target_log = log2(max(target_luma, 1e-4f));
    float alpha = 1.0f - exp(-dt * speed);
    float adapted_luma = exp2(lerp(prev_log, target_log, alpha));

    curr_adapted_out[uint2(0, 0)] = clamp(adapted_luma, 0.008f, 12.0f);
}
