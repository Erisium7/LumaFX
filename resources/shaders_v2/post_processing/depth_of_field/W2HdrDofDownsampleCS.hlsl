#include "GameData.hlsli"
#include "CustomData.hlsli"
#include "GBuffer.hlsli"
#include "Common.hlsli"

Texture2D<float3> hdr_color_in : register(t50);
Texture2D<float> _hairworks_mask;
RWTexture2D<float4> half_color_coc_out : register(u0);
RWTexture2D<float> half_max_coc_out : register(u1);

groupshared float gs_dialogue_focus;

float ComputeDialogueFocusDepth()
{
    int2 max_coord = int2(screenDimensions.xy) - 1;
    float min_valid_d = max(w2_dialogue_min_focus_distance, 1.0f);

    float skin_depths[15];
    float skin_weights[15];
    int skin_count = 0;

    float char_depths[15];
    float char_weights[15];
    int char_count = 0;

    // 5x3 rule-of-thirds weighted grid spanning speaker faces/torsos across the frame
    [unroll]
    for (int gy = -1; gy <= 1; gy++)
    {
        [unroll]
        for (int gx = -2; gx <= 2; gx++)
        {
            float2 uv = float2(0.50f + gx * 0.12f, 0.40f + gy * 0.09f);
            int2 c = clamp(int2(uv * screenDimensions.xy), int2(0, 0), max_coord);
            float d = DeviceToSceneDepth(_g_buffer_depth.Load(int3(c, 0)));

            if (d >= min_valid_d && d <= 12.0f)
            {
                float center_w = 1.0f / (1.0f + (float)(gx * gx) * 0.25f + (float)(gy * gy) * 0.25f);
                uint st = _g_buffer_stencil.Load(int3(c, 0)).y;
                if ((st & STENCIL_BIT_CHARACTER_HAIR_SKIN) != 0)
                {
                    skin_depths[skin_count] = d;
                    skin_weights[skin_count] = center_w;
                    skin_count++;
                }
                else if ((st & STENCIL_BIT_CHARACTER) != 0)
                {
                    char_depths[char_count] = d;
                    char_weights[char_count] = center_w;
                    char_count++;
                }
            }
        }
    }

    // No character/skin detected (wide establishing shot, pan, scenery, prop) -> disable dialogue blur cleanly!
    if (skin_count == 0 && char_count == 0)
    {
        return 1000.0f;
    }

    // Pick closest subject cluster (within 1.5m of nearest character/face) so foreground speaker stays 100% sharp
    float min_d = 100.0f;
    if (skin_count > 0)
    {
        for (int s0 = 0; s0 < skin_count; s0++) min_d = min(min_d, skin_depths[s0]);
        float sum_d = 0.0f, sum_w = 0.0f;
        for (int s1 = 0; s1 < skin_count; s1++)
        {
            if (skin_depths[s1] <= min_d + 1.5f)
            {
                sum_d += skin_depths[s1] * skin_weights[s1];
                sum_w += skin_weights[s1];
            }
        }
        return clamp(sum_d / max(sum_w, 1e-4f), min_valid_d, 12.0f);
    }

    for (int c0 = 0; c0 < char_count; c0++) min_d = min(min_d, char_depths[c0]);
    float sum_d = 0.0f, sum_w = 0.0f;
    for (int c1 = 0; c1 < char_count; c1++)
    {
        if (char_depths[c1] <= min_d + 1.5f)
        {
            sum_d += char_depths[c1] * char_weights[c1];
            sum_w += char_weights[c1];
        }
    }
    return clamp(sum_d / max(sum_w, 1e-4f), min_valid_d, 12.0f);
}

float ComputePixelCoC(int2 full_coord, float focus_dist, float blur_dist)
{
    // HairWorks does not write deferred depth -> never blur foreground HairWorks fur/hair into background bokeh!
    if (_hairworks_mask.Load(int3(full_coord, 0)) > 0.05f)
    {
        return 0.0f;
    }
    float d = DeviceToSceneDepth(_g_buffer_depth.Load(int3(full_coord, 0)));
    if (d <= focus_dist)
    {
        return 0.0f;
    }
    float coc = Rescale(focus_dist, blur_dist, d);
    return pow(saturate(coc), 0.85f);
}

[numthreads(8, 8, 1)]
void CSMain(uint3 thread_id : SV_DispatchThreadID, uint group_idx : SV_GroupIndex)
{
    // Compute dialogue auto-focus ONCE per 8x8 threadgroup instead of 64x redundantly!
    if (group_idx == 0)
    {
        gs_dialogue_focus = (is_cutscene && enable_w2_dialogue_dof) ? ComputeDialogueFocusDepth() : 2.6f;
    }
    GroupMemoryBarrierWithGroupSync();

    uint half_w = max(1u, (uint)screenDimensions.x >> 1);
    uint half_h = max(1u, (uint)screenDimensions.y >> 1);
    if (thread_id.x >= half_w || thread_id.y >= half_h)
    {
        return;
    }

    float focus_dist = gameplay_dof_focus_distance;
    float blur_dist = max(gameplay_dof_blur_distance, focus_dist + 8.0f);
    if (is_cutscene && enable_w2_dialogue_dof)
    {
        if (gs_dialogue_focus > 500.0f)
        {
            half_color_coc_out[thread_id.xy] = 0.0f;
            half_max_coc_out[thread_id.xy] = 0.0f;
            return;
        }
        // Generous cinematic focus zone so both speaking characters & shoulders stay tack-sharp
        focus_dist = max(gs_dialogue_focus * 1.18f, gs_dialogue_focus + 1.8f);
        blur_dist = focus_dist + max(gs_dialogue_focus * 2.5f, 14.0f);
    }

    int2 base = int2(thread_id.xy) * 2;
    int2 max_coord = int2(screenDimensions.xy) - 1;

    int2 c00 = min(base + int2(0, 0), max_coord);
    int2 c10 = min(base + int2(1, 0), max_coord);
    int2 c01 = min(base + int2(0, 1), max_coord);
    int2 c11 = min(base + int2(1, 1), max_coord);

    float coc00 = ComputePixelCoC(c00, focus_dist, blur_dist);
    float coc10 = ComputePixelCoC(c10, focus_dist, blur_dist);
    float coc01 = ComputePixelCoC(c01, focus_dist, blur_dist);
    float coc11 = ComputePixelCoC(c11, focus_dist, blur_dist);

    float max_coc = max(max(coc00, coc10), max(coc01, coc11));
    if (max_coc <= 0.001f)
    {
        half_color_coc_out[thread_id.xy] = 0.0f;
        half_max_coc_out[thread_id.xy] = 0.0f;
        return;
    }

    float3 col00 = SafeHdr(hdr_color_in.Load(int3(c00, 0)));
    float3 col10 = SafeHdr(hdr_color_in.Load(int3(c10, 0)));
    float3 col01 = SafeHdr(hdr_color_in.Load(int3(c01, 0)));
    float3 col11 = SafeHdr(hdr_color_in.Load(int3(c11, 0)));

    float3 premul = (col00 * coc00 + col10 * coc10 + col01 * coc01 + col11 * coc11) * 0.25f;
    float avg_coc = (coc00 + coc10 + coc01 + coc11) * 0.25f;

    half_color_coc_out[thread_id.xy] = float4(premul, avg_coc);
    half_max_coc_out[thread_id.xy] = max_coc;
}
