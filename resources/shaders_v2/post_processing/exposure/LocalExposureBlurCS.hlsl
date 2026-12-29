#include "GameData.hlsli"
#include "Common.hlsli"
#include "post_processing/bloom/BloomCommon.hlsli"

// Separable 9-Tap Wide Gaussian Blur on 1/16-Res Local Log-Luminance Grid (zero halos!)
Texture2D<float> local_luma_in : register(t50);
RWTexture2D<float> local_luma_out : register(u0);

static const float GAUSS_W[5] = { 0.227027f, 0.1945946f, 0.1216216f, 0.054054f, 0.016216f };

[numthreads(8, 8, 1)]
void CSMain(uint3 thread_id : SV_DispatchThreadID)
{
    uint lw = max(1u, (uint)screenDimensions.x >> 4);
    uint lh = max(1u, (uint)screenDimensions.y >> 4);
    if (thread_id.x >= lw || thread_id.y >= lh)
    {
        return;
    }

    int2 c = int2(thread_id.xy);
    int2 max_c = int2((int)lw - 1, (int)lh - 1);
    int2 axis = (bloom_upscale_weight_0 > 0.5f) ? int2(1, 0) : int2(0, 1);

    float sum = local_luma_in.Load(int3(c, 0)) * GAUSS_W[0];
    [unroll]
    for (int i = 1; i <= 4; i++)
    {
        int2 c_p = clamp(c + axis * (i * 2), int2(0, 0), max_c);
        int2 c_m = clamp(c - axis * (i * 2), int2(0, 0), max_c);
        sum += (local_luma_in.Load(int3(c_p, 0)) + local_luma_in.Load(int3(c_m, 0))) * GAUSS_W[i];
    }

    local_luma_out[thread_id.xy] = sum;
}
