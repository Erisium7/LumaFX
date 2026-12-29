#include "GameData.hlsli"

// Extracts per-pixel HairWorks coverage alpha from HairWorks resolve buffer (t50)
// so screen-space post-processing (DoF, SSSSS, SSILVB, SSR, LocalLightPCSS, DLAA)
// protects HairWorks fur/hair strands that do not write to the deferred G-buffer!
Texture2D<float4> hairworks_color_in : register(t50);
RWTexture2D<unorm float> hairworks_mask_out : register(u0);

[numthreads(8, 8, 1)]
void CSMain(uint3 thread_id : SV_DispatchThreadID)
{
    uint width = (uint)screenDimensions.x;
    uint height = (uint)screenDimensions.y;
    if (thread_id.x >= width || thread_id.y >= height)
    {
        return;
    }

    float hw_alpha = saturate(hairworks_color_in.Load(int3(thread_id.xy, 0)).a);
    float prev_mask = hairworks_mask_out[thread_id.xy];
    hairworks_mask_out[thread_id.xy] = max(prev_mask, hw_alpha);
}
