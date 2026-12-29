#include "GameData.hlsli"
#include "Common.hlsli"

// 1/16-Res Log-Luminance Downsample for Halo-Free Local Tonemapping (120x68 at 1080p!)
Texture2D<float3> hdr_in : register(t50);
RWTexture2D<float> local_luma_out : register(u0);

[numthreads(8, 8, 1)]
void CSMain(uint3 thread_id : SV_DispatchThreadID)
{
    uint lw = max(1u, (uint)screenDimensions.x >> 4);
    uint lh = max(1u, (uint)screenDimensions.y >> 4);
    if (thread_id.x >= lw || thread_id.y >= lh)
    {
        return;
    }

    int2 base = int2(thread_id.xy) * 16;
    int2 max_c = int2(screenDimensions.xy) - 1;

    // 4x4 stratified taps inside each 16x16 screen tile
    float log_sum = 0.0f;
    [unroll]
    for (int ty = 0; ty < 4; ty++)
    {
        [unroll]
        for (int tx = 0; tx < 4; tx++)
        {
            int2 c = min(base + int2(tx * 4 + 2, ty * 4 + 2), max_c);
            float l = max(Luminance(SafeHdr(hdr_in.Load(int3(c, 0)))), 1e-4f);
            log_sum += clamp(log2(l), -8.0f, 6.0f);
        }
    }

    local_luma_out[thread_id.xy] = log_sum * (1.0f / 16.0f);
}
