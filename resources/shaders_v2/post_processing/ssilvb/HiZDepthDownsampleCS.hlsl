#include "Common.hlsli"
#include "post_processing/bloom/BloomCommon.hlsli"

Texture2D<float2> hiz_src : register(t50);
RWTexture2D<float2> hiz_dst : register(u0);

[numthreads(8, 8, 1)]
void CSMain(uint3 thread_id : SV_DispatchThreadID)
{
    uint dst_w = (uint)target_texture_size.x;
    uint dst_h = (uint)target_texture_size.y;
    if (thread_id.x >= dst_w || thread_id.y >= dst_h)
    {
        return;
    }

    int2 src_max = int2((int)source_texture_size.x - 1, (int)source_texture_size.y - 1);
    int2 base = int2(thread_id.xy) * 2;

    float2 s00 = hiz_src.Load(int3(min(base + int2(0, 0), src_max), 0));
    float2 s10 = hiz_src.Load(int3(min(base + int2(1, 0), src_max), 0));
    float2 s01 = hiz_src.Load(int3(min(base + int2(0, 1), src_max), 0));
    float2 s11 = hiz_src.Load(int3(min(base + int2(1, 1), src_max), 0));

    float d_min = min(min(s00.x, s10.x), min(s01.x, s11.x));
    float d_max = max(max(s00.y, s10.y), max(s01.y, s11.y));

    hiz_dst[thread_id.xy] = float2(d_min, d_max);
}
