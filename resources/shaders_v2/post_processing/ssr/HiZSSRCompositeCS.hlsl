#include "GameData.hlsli"
#include "CustomData.hlsli"
#include "GBuffer.hlsli"
#include "Common.hlsli"
#include "RainWetnessCommon.hlsli"
#include "FogCommon.hlsli"

// Full-Resolution Depth-Bilateral Upsample & Fresnel Physical Composite for Hi-Z SSR
Texture2D<float3> hdr_scene_in : register(t50);
Texture2D<float4> ssr_denoised : register(t51);
Texture2D<float4> half_normal_depth : register(t52);
Texture2D<float> _hairworks_mask;
RWTexture2D<float3> hdr_scene_out : register(u0);

[numthreads(8, 8, 1)]
void CSMain(uint3 thread_id : SV_DispatchThreadID)
{
    uint width = (uint)screenDimensions.x;
    uint height = (uint)screenDimensions.y;
    if (thread_id.x >= width || thread_id.y >= height)
    {
        return;
    }

    int2 full_coord = int2(thread_id.xy);
    float3 hdr_col = SafeHdr(hdr_scene_in.Load(int3(full_coord, 0)));

    float dev_depth = _g_buffer_depth.Load(int3(full_coord, 0));
    float center_depth = DeviceToSceneDepth(dev_depth);

    uint half_w = max(1u, width >> 1);
    uint half_h = max(1u, height >> 1);
    int2 hc_center = min(full_coord >> 1, int2((int)half_w - 1, (int)half_h - 1));
    float4 hnd_c = half_normal_depth.Load(int3(hc_center, 0));
    float eff_roughness = hnd_c.w;

    [branch]
    if (center_depth >= 85.0f || center_depth <= 0.10f || eff_roughness > hiz_ssr_max_roughness)
    {
        hdr_scene_out[thread_id.xy] = hdr_col;
        return;
    }

    uint stencil = _g_buffer_stencil.Load(int3(full_coord, 0)).y;
    // Never composite half-res SSR onto character armor/swords/scabbards/clothes (causes noisy metal speckles & wet/oily look!)
    if ((stencil & (STENCIL_BIT_CHARACTER | STENCIL_BIT_CHARACTER_HAIR_SKIN | STENCIL_BIT_VEGETATION)) != 0
        || _hairworks_mask.Load(int3(full_coord, 0)) > 0.05f)
    {
        hdr_scene_out[thread_id.xy] = hdr_col;
        return;
    }

    // 2x2 depth-bilateral upsample of half-res SSR
    float2 half_pos = (float2(full_coord) + 0.5f) * 0.5f - 0.5f;
    int2 base_h = clamp(int2(floor(half_pos)), int2(0, 0), int2((int)half_w - 1, (int)half_h - 1));
    float2 frac_h = saturate(half_pos - float2(base_h));

    float inv_phi = 1.0f / max(center_depth * 0.06f, 0.04f);
    float4 ssr_sum = 0.0f;
    float w_sum = 0.0f;

    [unroll]
    for (int dy = 0; dy <= 1; dy++)
    {
        [unroll]
        for (int dx = 0; dx <= 1; dx++)
        {
            int2 hc = min(base_h + int2(dx, dy), int2((int)half_w - 1, (int)half_h - 1));
            float s_depth = half_normal_depth.Load(int3(hc, 0)).z;
            float bil_w = ((dx == 0) ? (1.0f - frac_h.x) : frac_h.x) * ((dy == 0) ? (1.0f - frac_h.y) : frac_h.y);
            float depth_w = exp(-abs(center_depth - s_depth) * inv_phi);
            float w = bil_w * depth_w + 1e-4f;
            ssr_sum += ssr_denoised.Load(int3(hc, 0)) * w;
            w_sum += w;
        }
    }

    float4 ssr = ssr_sum / max(w_sum, 1e-4f);
    if (ssr.a <= 0.005f)
    {
        hdr_scene_out[thread_id.xy] = hdr_col;
        return;
    }

    // Physical Fresnel Schlick weighting with roughness attenuation
    float3 world_pos = PixelToWorldPosition(full_coord, dev_depth);
    float3 normal_ws = OctDecodeNormal(hnd_c.xy);
    float3 view_dir = normalize(cameraPosition.xyz - world_pos);
    float n_dot_v = saturate(dot(normal_ws, view_dir));

    float3 spec_srgb = _g_buffer_specular_mask.Load(int3(full_coord, 0)).rgb;
    float3 F0 = max(pow(max(spec_srgb, 0.0f), 2.2f), float3(0.03f, 0.03f, 0.03f));

    // Rain puddles use clean water IOR F0 = 0.025 with crisp grazing Fresnel
    float one_minus_nv = 1.0f - n_dot_v;
    float om2 = one_minus_nv * one_minus_nv;
    float fresnel_pow = om2 * om2 * one_minus_nv;
    float3 F = F0 + (max(float3(1.0f - eff_roughness, 1.0f - eff_roughness, 1.0f - eff_roughness), F0) - F0) * fresnel_pow;

    float rough_fade = 1.0f - smoothstep(hiz_ssr_max_roughness * 0.35f, min(hiz_ssr_max_roughness, 0.46f), eff_roughness);
    float dist_fade = 1.0f - smoothstep(45.0f, 82.0f, center_depth);
    // Fade SSR cleanly behind scene fog so reflections never paint OVER distant mist
    float fog_vis;
    float3 fog_ins_unused;
    ComputeSceneFogExact(world_pos, fog_vis, fog_ins_unused);
    float3 weight = saturate(F * (ssr.a * rough_fade * dist_fade * fog_vis * hiz_ssr_intensity));

    // Energy-conserving reflection blend (smoothly replaces flat cubemap ambient on wet streets/puddles/armor!)
    float3 out_col = lerp(hdr_col, max(ssr.rgb, hdr_col * 0.35f), weight);
    hdr_scene_out[thread_id.xy] = max(0.0f, out_col);
}
