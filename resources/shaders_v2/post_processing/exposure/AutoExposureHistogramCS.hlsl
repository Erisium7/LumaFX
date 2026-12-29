#include "GameData.hlsli"
#include "CustomData.hlsli"
#include "Common.hlsli"

// Quarter-Res 64-Bin Center-Weighted Log-Luminance Histogram for Smooth Eye Adaptation
Texture2D<float3> hdr_in : register(t50);
RWTexture2D<uint> histogram_out : register(u0);

groupshared uint gs_bins[64];

static const float AE_MIN_LOG_LUMA = -8.0f;
static const float AE_MAX_LOG_LUMA =  6.0f;

[numthreads(16, 16, 1)]
void CSMain(uint3 thread_id : SV_DispatchThreadID, uint group_idx : SV_GroupIndex)
{
    if (group_idx < 64u)
    {
        gs_bins[group_idx] = 0u;
    }
    GroupMemoryBarrierWithGroupSync();

    uint qw = max(1u, (uint)screenDimensions.x >> 2);
    uint qh = max(1u, (uint)screenDimensions.y >> 2);

    if (thread_id.x < qw && thread_id.y < qh)
    {
        int2 full_c = min(int2(thread_id.xy) * 4 + int2(1, 1), int2(screenDimensions.xy) - 1);
        float3 col = SafeHdr(hdr_in.Load(int3(full_c, 0)));
        float luma = max(Luminance(col), 1e-4f);

        // Center-weighted metering (prioritizes central gameplay view over bright sky strip or dark corners)
        float2 uv = (float2(thread_id.xy) + 0.5f) / float2((float)qw, (float)qh);
        float2 d = uv - float2(0.5f, 0.52f);
        float center_w = exp(-dot(d, d) * 3.2f);
        uint weight_u = max(1u, (uint)round(center_w * 8.0f));

        float log_l = clamp(log2(luma), AE_MIN_LOG_LUMA, AE_MAX_LOG_LUMA);
        float norm = (log_l - AE_MIN_LOG_LUMA) / (AE_MAX_LOG_LUMA - AE_MIN_LOG_LUMA);
        uint bin = min((uint)(norm * 63.0f + 0.5f), 63u);

        InterlockedAdd(gs_bins[bin], weight_u);
    }

    GroupMemoryBarrierWithGroupSync();

    if (group_idx < 64u && gs_bins[group_idx] > 0u)
    {
        InterlockedAdd(histogram_out[uint2(group_idx, 0)], gs_bins[group_idx]);
    }
}
