#include "GameData.hlsli"
#include "CustomData.hlsli"
#include "GBuffer.hlsli"
#include "Common.hlsli"

Texture2D<float3> hdr_scene_in : register(t50);
Texture2D<float> _hairworks_mask;
RWTexture2D<float3> hdr_sss_h_out : register(u0);

// 9-tap (radius +/-4) Jimenez Gaussian-sum RGB skin diffusion profile
static const int SSSSS_RADIUS_TAPS = 4;
static const float3 SSSSS_WEIGHTS[5] =
{
    float3(0.2200, 0.4400, 0.6400), // tap 0 (center)
    float3(0.1750, 0.1850, 0.1350), // tap +/-1
    float3(0.1150, 0.0650, 0.0320), // tap +/-2
    float3(0.0650, 0.0220, 0.0100), // tap +/-3
    float3(0.0350, 0.0080, 0.0030), // tap +/-4
};

bool IsSkinPixel(int2 coord)
{
    // Never bleed HairWorks fur collars / hair strands into skin SSS!
    if (_hairworks_mask.Load(int3(coord, 0)) > 0.04f)
    {
        return false;
    }
    uint stencil = _g_buffer_stencil.Load(int3(coord, 0)).y;
    if ((stencil & STENCIL_BIT_CHARACTER_HAIR_SKIN) == 0)
    {
        return false;
    }
    uint obj_mask = DecodeGBufferObjectMask(_g_buffer_specular_mask.Load(int3(coord, 0)).w);
    return obj_mask != G_BUFFER_OBJECT_MASK_HAIR;
}

[numthreads(8, 8, 1)]
void CSMain(uint3 thread_id : SV_DispatchThreadID)
{
    int width = (int)screenDimensions.x;
    int height = (int)screenDimensions.y;
    if ((int)thread_id.x >= width || (int)thread_id.y >= height)
    {
        return;
    }

    int2 center_coord = int2(thread_id.xy);
    float3 center_color = SafeHdr(hdr_scene_in.Load(int3(center_coord, 0)));

    [branch]
    if (!enable_sssss || !IsSkinPixel(center_coord))
    {
        hdr_sss_h_out[thread_id.xy] = center_color;
        return;
    }

    float center_depth = DeviceToSceneDepth(_g_buffer_depth.Load(int3(center_coord, 0)));
    float center_luma = max(Luminance(center_color), 1e-4f);

    float max_step_px = clamp((sssss_radius * 0.0095f) * screenDimensions.y / max(center_depth * 0.85f, 0.30f), 1.0f, 12.0f);
    float step_px = max_step_px / (float)SSSSS_RADIUS_TAPS;
    float depth_tolerance = max(0.022f * center_depth, 0.010f);

    float3 accum = center_color * SSSSS_WEIGHTS[0];

    [unroll]
    for (int i = 1; i <= SSSSS_RADIUS_TAPS; i++)
    {
        int offset = max(1, (int)round(i * step_px));
        float3 w = SSSSS_WEIGHTS[i];

        int2 coord_pos = int2(min(center_coord.x + offset, width - 1), center_coord.y);
        int2 coord_neg = int2(max(center_coord.x - offset, 0), center_coord.y);

        float3 col_pos = center_color;
        if (IsSkinPixel(coord_pos))
        {
            float d_pos = DeviceToSceneDepth(_g_buffer_depth.Load(int3(coord_pos, 0)));
            float depth_w = saturate(1.0f - abs(d_pos - center_depth) / depth_tolerance);
            float3 s_col = SafeHdr(hdr_scene_in.Load(int3(coord_pos, 0)));
            float luma_diff = abs(Luminance(s_col) - center_luma) / max(center_luma, 0.05f);
            float edge_w = exp(-luma_diff * 1.75f);
            col_pos = lerp(center_color, s_col, depth_w * edge_w);
        }

        float3 col_neg = center_color;
        if (IsSkinPixel(coord_neg))
        {
            float d_neg = DeviceToSceneDepth(_g_buffer_depth.Load(int3(coord_neg, 0)));
            float depth_w = saturate(1.0f - abs(d_neg - center_depth) / depth_tolerance);
            float3 s_col = SafeHdr(hdr_scene_in.Load(int3(coord_neg, 0)));
            float luma_diff = abs(Luminance(s_col) - center_luma) / max(center_luma, 0.05f);
            float edge_w = exp(-luma_diff * 1.75f);
            col_neg = lerp(center_color, s_col, depth_w * edge_w);
        }

        accum += (col_pos + col_neg) * w;
    }

    hdr_sss_h_out[thread_id.xy] = accum;
}
