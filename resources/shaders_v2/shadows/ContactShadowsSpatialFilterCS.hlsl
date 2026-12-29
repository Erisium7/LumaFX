#include "CustomData.hlsli"
#include "GameData.hlsli"
#include "GBuffer.hlsli"

Texture2D<float> screen_space_shadow_mask : register(t42);
Texture2D<float> cascade_shadow_mask : register(t43);

RWTexture2D<float> combined_shadow_mask : register(u0);

SamplerState _linear_sampler;

[numthreads(8, 8, 1)]
void CSMain(uint3 thread_id : SV_DispatchThreadID)
{
    float device_depth = _g_buffer_depth.Load(int3(thread_id.xy, 0));
    [branch]
    if (device_depth == 0)
    {
        return;
    }
    float scene_depth = DeviceToSceneDepth(device_depth);
    uint stencil_bits = _g_buffer_stencil.Load(int3(thread_id.xy, 0)).y;
    bool is_character = (stencil_bits & (STENCIL_BIT_CHARACTER | STENCIL_BIT_CHARACTER_HAIR_SKIN)) != 0;
    float current = screen_space_shadow_mask.Load(int3(thread_id.xy, 0));
    float cascade_shadow = cascade_shadow_mask.Load(int3(thread_id.xy, 0));

    int2 max_coord = int2(screenDimensions.xy) - 1;

    // Skin/faces: combine cascade shadow + noise-free hood/hat/collar contact shadow and apply tight 3x3
    // depth+normal bilateral polish strictly across skin pixels -> velvety hood shadows & zero face stairstepping!
    [branch]
    if ((stencil_bits & STENCIL_BIT_CHARACTER_HAIR_SKIN) != 0)
    {
        float3 center_normal = DecompressGBufferNormal(_g_buffer_normal_roughness.Load(int3(thread_id.xy, 0)).xyz);
        float center_comb = min(cascade_shadow, current);
        float sh_sum = center_comb * 1.5f;
        float w_sum = 1.5f;
        float inv_d_phi = 1.0f / max(scene_depth * 0.015f, 0.008f);

        [unroll]
        for (int sx = -1; sx <= 1; sx++)
        {
            [unroll]
            for (int sy = -1; sy <= 1; sy++)
            {
                if (sx == 0 && sy == 0) continue;
                int2 spos = clamp(int2(thread_id.xy) + int2(sx, sy), int2(0, 0), max_coord);
                uint ns = _g_buffer_stencil.Load(int3(spos, 0)).y;
                if ((ns & STENCIL_BIT_CHARACTER_HAIR_SKIN) == 0) continue;
                float nd = DeviceToSceneDepth(_g_buffer_depth.Load(int3(spos, 0)));
                float3 nn = DecompressGBufferNormal(_g_buffer_normal_roughness.Load(int3(spos, 0)).xyz);
                float dw = exp(-abs(scene_depth - nd) * inv_d_phi);
                float nw = pow(saturate(dot(center_normal, nn)), 6.0f);
                float w = dw * nw;
                float n_comb = min(cascade_shadow_mask.Load(int3(spos, 0)), screen_space_shadow_mask.Load(int3(spos, 0)));
                sh_sum += n_comb * w;
                w_sum += w;
            }
        }
        combined_shadow_mask[thread_id.xy] = sh_sum / max(w_sum, 1e-4f);
        return;
    }

    float total = 0;
    float weight_sum = 0;
    float depth_thresh = is_character ? 0.08f : 0.02f;

    [unroll]
    for (int x = -1; x <= 1; x++)
    {
        [unroll]
        for (int y = -1; y <= 1; y++)
        {
            int2 pos = int2(thread_id.xy) + int2(x, y);
            if (any(pos < 0) || any(pos > max_coord))
            {
                continue;
            }
            float neighbor_scene_depth = DeviceToSceneDepth(_g_buffer_depth.Load(int3(pos, 0)));
            float sim = GetDepthSimilarity(scene_depth, neighbor_scene_depth, is_character ? 0.04f : 0.01f);
            if (sim < depth_thresh)
            {
                continue;
            }
            total += screen_space_shadow_mask.Load(int3(pos, 0)) * sim;
            weight_sum += sim;
        }
    }
    float contact_shadow = weight_sum > 0.001f ? total / weight_sum : current;

    combined_shadow_mask[thread_id.xy] = min(contact_shadow, cascade_shadow);
}