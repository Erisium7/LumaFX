#include "GameData.hlsli"
#include "CustomData.hlsli"
#include "GBuffer.hlsli"
#include "Common.hlsli"

Texture2D<float3> hdr_sss_h_in : register(t50);
Texture2D<float3> hdr_original_in : register(t51);
Texture2D<float> _hairworks_mask;
RWTexture2D<float3> hdr_scene_out : register(u0);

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
    float3 orig_color = SafeHdr(hdr_original_in.Load(int3(center_coord, 0)));

    [branch]
    if (!enable_sssss || !IsSkinPixel(center_coord))
    {
        hdr_scene_out[thread_id.xy] = orig_color;
        return;
    }

    float3 center_h = SafeHdr(hdr_sss_h_in.Load(int3(center_coord, 0)));
    float center_depth = DeviceToSceneDepth(_g_buffer_depth.Load(int3(center_coord, 0)));
    float center_luma = max(Luminance(orig_color), 1e-4f);

    float max_step_px = clamp((sssss_radius * 0.0095f) * screenDimensions.y / max(center_depth * 0.85f, 0.30f), 1.0f, 12.0f);
    float step_px = max_step_px / (float)SSSSS_RADIUS_TAPS;
    float depth_tolerance = max(0.022f * center_depth, 0.010f);

    float3 accum = center_h * SSSSS_WEIGHTS[0];

    [unroll]
    for (int i = 1; i <= SSSSS_RADIUS_TAPS; i++)
    {
        int offset = max(1, (int)round(i * step_px));
        float3 w = SSSSS_WEIGHTS[i];

        int2 coord_pos = int2(center_coord.x, min(center_coord.y + offset, height - 1));
        int2 coord_neg = int2(center_coord.x, max(center_coord.y - offset, 0));

        float3 col_pos = center_h;
        if (IsSkinPixel(coord_pos))
        {
            float d_pos = DeviceToSceneDepth(_g_buffer_depth.Load(int3(coord_pos, 0)));
            float depth_w = saturate(1.0f - abs(d_pos - center_depth) / depth_tolerance);
            float3 s_col = SafeHdr(hdr_sss_h_in.Load(int3(coord_pos, 0)));
            float luma_diff = abs(Luminance(s_col) - center_luma) / max(center_luma, 0.05f);
            float edge_w = exp(-luma_diff * 1.75f);
            col_pos = lerp(center_h, s_col, depth_w * edge_w);
        }

        float3 col_neg = center_h;
        if (IsSkinPixel(coord_neg))
        {
            float d_neg = DeviceToSceneDepth(_g_buffer_depth.Load(int3(coord_neg, 0)));
            float depth_w = saturate(1.0f - abs(d_neg - center_depth) / depth_tolerance);
            float3 s_col = SafeHdr(hdr_sss_h_in.Load(int3(coord_neg, 0)));
            float luma_diff = abs(Luminance(s_col) - center_luma) / max(center_luma, 0.05f);
            float edge_w = exp(-luma_diff * 1.75f);
            col_neg = lerp(center_h, s_col, depth_w * edge_w);
        }

        accum += (col_pos + col_neg) * w;
    }

    // Frequency separation: preserve 95% of crisp high-frequency skin pores, scars, stubble & eyes
    float3 c_l = SafeHdr(hdr_original_in.Load(int3(max(center_coord.x - 1, 0), center_coord.y, 0)));
    float3 c_r = SafeHdr(hdr_original_in.Load(int3(min(center_coord.x + 1, width - 1), center_coord.y, 0)));
    float3 c_u = SafeHdr(hdr_original_in.Load(int3(center_coord.x, max(center_coord.y - 1, 0), 0)));
    float3 c_d = SafeHdr(hdr_original_in.Load(int3(center_coord.x, min(center_coord.y + 1, height - 1), 0)));
    float3 local_mean = (orig_color * 2.0f + c_l + c_r + c_u + c_d) * (1.0f / 6.0f);
    float3 high_freq_detail = orig_color - local_mean;

    float3 sss_recombined = max(0.0f, accum + high_freq_detail * 0.95f);

    float dist_fade = 1.0f - smoothstep(10.0f, 24.0f, center_depth);
    float blend = saturate(sssss_strength * 0.45f) * dist_fade;

    float3 result_color = lerp(orig_color, sss_recombined, blend);
    hdr_scene_out[thread_id.xy] = max(0.0f, result_color);
}
