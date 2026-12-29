#include "GameData.hlsli"
#include "CustomData.hlsli"
#include "GBuffer.hlsli"
#include "Common.hlsli"

Texture2D<float3> hdr_sharp_in : register(t50);
Texture2D<float4> half_blurred_in : register(t51);
Texture2D<float> _hairworks_mask;
RWTexture2D<float3> hdr_out : register(u0);

SamplerState _linear_sampler;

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

    if (skin_count == 0 && char_count == 0)
    {
        return 1000.0f;
    }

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

[numthreads(8, 8, 1)]
void CSMain(uint3 thread_id : SV_DispatchThreadID, uint group_idx : SV_GroupIndex)
{
    if (group_idx == 0)
    {
        gs_dialogue_focus = (is_cutscene && enable_w2_dialogue_dof) ? ComputeDialogueFocusDepth() : 2.6f;
    }
    GroupMemoryBarrierWithGroupSync();

    uint width = (uint)screenDimensions.x;
    uint height = (uint)screenDimensions.y;
    if (thread_id.x >= width || thread_id.y >= height)
    {
        return;
    }

    int3 coord = int3(thread_id.xy, 0);
    float3 sharp_col = SafeHdr(hdr_sharp_in.Load(coord));

    // HairWorks fur/hair does not write G-buffer depth -> keep HairWorks 100% sharp with zero DoF cutout halo!
    float hw_mask = _hairworks_mask.Load(coord);
    if (hw_mask > 0.05f)
    {
        hdr_out[thread_id.xy] = sharp_col;
        return;
    }

    float focus_dist = gameplay_dof_focus_distance;
    float blur_dist = max(gameplay_dof_blur_distance, focus_dist + 8.0f);
    float intensity = gameplay_dof_intensity;

    if (is_cutscene && enable_w2_dialogue_dof)
    {
        if (gs_dialogue_focus > 500.0f)
        {
            hdr_out[thread_id.xy] = sharp_col;
            return;
        }
        focus_dist = max(gs_dialogue_focus * 1.18f, gs_dialogue_focus + 1.8f);
        blur_dist = focus_dist + max(gs_dialogue_focus * 2.5f, 14.0f);
        intensity = w2_dialogue_dof_intensity;
    }

    float d = DeviceToSceneDepth(_g_buffer_depth.Load(coord));
    if (d <= focus_dist)
    {
        hdr_out[thread_id.xy] = sharp_col;
        return;
    }

    // Protect foreground/speaking characters & faces in cutscenes so speakers NEVER blur out!
    uint st_bits = _g_buffer_stencil.Load(coord).y;
    float char_protect = 1.0f;
    if (is_cutscene && enable_w2_dialogue_dof && (st_bits & (STENCIL_BIT_CHARACTER | STENCIL_BIT_CHARACTER_HAIR_SKIN)) != 0)
    {
        char_protect = smoothstep(gs_dialogue_focus + 3.5f, gs_dialogue_focus + 9.0f, d);
    }

    float coc = pow(Rescale(focus_dist, blur_dist, d), 0.90f);
    float blend = smoothstep(0.04f, 0.30f, coc * intensity) * char_protect;
    [branch]
    if (blend <= 0.001f)
    {
        hdr_out[thread_id.xy] = sharp_col;
        return;
    }

    float2 uv = ThreadIdToTexCoord(thread_id.xy, screenDimensions.zw);
    float4 bokeh = half_blurred_in.SampleLevel(_linear_sampler, uv, 0);
    float valid = smoothstep(0.015f, 0.14f, bokeh.a);
    float3 final_col = lerp(sharp_col, SafeHdr(bokeh.rgb), blend * valid);

    hdr_out[thread_id.xy] = final_col;
}
