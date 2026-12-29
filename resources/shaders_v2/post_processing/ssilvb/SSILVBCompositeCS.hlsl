#include "GameData.hlsli"
#include "CustomData.hlsli"
#include "GBuffer.hlsli"
#include "Common.hlsli"
#include "RainWetnessCommon.hlsli"
#include "FogCommon.hlsli"

// Full-Resolution Joint Depth+Normal Bilateral Upsample & Physical Composite for SSILVB (VBAO + Multi-Bounce VBGI)
// Reads compact half_normal_depth cache instead of 4x full-res G-Buffer random loads!
Texture2D<float3> hdr_scene_in : register(t50);
Texture2D<float4> denoised_gi_ao : register(t51);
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
    float inv_d = dev_depth * cameraDepthRange.x + cameraDepthRange.y;

    [branch]
    if (inv_d >= 0.9999f)
    {
        if (ssilvb_debug_view == 1) hdr_scene_out[thread_id.xy] = 0.0f;
        else if (ssilvb_debug_view == 2) hdr_scene_out[thread_id.xy] = 1.0f;
        else hdr_scene_out[thread_id.xy] = hdr_col;
        return;
    }

    float center_depth = DeviceToSceneDepth(dev_depth);
    float3 center_normal = DecompressGBufferNormal(_g_buffer_normal_roughness.Load(int3(full_coord, 0)).xyz);

    uint half_w = max(1u, width >> 1);
    uint half_h = max(1u, height >> 1);
    float2 half_pos = (float2(full_coord) + 0.5f) * 0.5f - 0.5f;
    int2 base_h = clamp(int2(floor(half_pos)), int2(0, 0), int2((int)half_w - 1, (int)half_h - 1));
    float2 frac_h = saturate(half_pos - float2(base_h));

    float inv_d_phi = 1.0f / max(center_depth * 0.025f, 0.015f);
    float4 gi_ao_sum = 0.0f;
    float w_sum = 0.0f;
    float4 closest_ssilvb = float4(0.0f, 0.0f, 0.0f, 1.0f);
    float closest_diff = 1e9f;

    [unroll]
    for (int dy = 0; dy <= 1; dy++)
    {
        [unroll]
        for (int dx = 0; dx <= 1; dx++)
        {
            int2 hc = min(base_h + int2(dx, dy), int2((int)half_w - 1, (int)half_h - 1));
            float4 s_hnd = half_normal_depth.Load(int3(hc, 0));
            float3 s_normal = OctDecodeNormal(s_hnd.xy);
            float d_diff = abs(center_depth - s_hnd.z);
            float4 s_val = denoised_gi_ao.Load(int3(hc, 0));

            if (d_diff < closest_diff)
            {
                closest_diff = d_diff;
                closest_ssilvb = s_val;
            }

            float bil_w = ((dx == 0) ? (1.0f - frac_h.x) : frac_h.x) * ((dy == 0) ? (1.0f - frac_h.y) : frac_h.y);
            float depth_w = exp(-d_diff * inv_d_phi);
            float nd = saturate(dot(center_normal, s_normal));
            float nd2 = nd * nd;
            float nd4 = nd2 * nd2;
            float normal_w = nd4 * nd4;
            float w = bil_w * depth_w * normal_w;

            gi_ao_sum += s_val * w;
            w_sum += w;
        }
    }

    float4 ssilvb;
    if (w_sum > 1e-3f)
    {
        ssilvb = gi_ao_sum / w_sum;
    }
    else
    {
        float max_match = max(center_depth * 0.14f, 0.22f);
        float fallback_blend = saturate(1.0f - (closest_diff - max_match) / max(max_match * 0.5f, 0.08f));
        ssilvb = lerp(float4(0.0f, 0.0f, 0.0f, 1.0f), closest_ssilvb, fallback_blend);
    }
    float3 gi_irrad = max(ssilvb.rgb, 0.0f);
    float vbao = saturate(ssilvb.a);

    if (ssilvb_debug_view == 2)
    {
        hdr_scene_out[thread_id.xy] = pow(vbao, 1.45f).xxx;
        return;
    }

    // HairWorks strands do not write G-buffer depth -> skip SSILVB so background-wall AO/GI never stains fur/hair!
    float hw_mask = _hairworks_mask.Load(int3(full_coord, 0));
    if (hw_mask > 0.05f && ssilvb_debug_view == 0)
    {
        hdr_scene_out[thread_id.xy] = hdr_col;
        return;
    }

    uint stencil = _g_buffer_stencil.Load(int3(full_coord, 0)).y;
    uint obj_mask = DecodeGBufferObjectMask(_g_buffer_specular_mask.Load(int3(full_coord, 0)).w);
    bool is_forward_skin = (stencil & STENCIL_BIT_CHARACTER_HAIR_SKIN) != 0;
    bool is_vegetation = ((stencil & STENCIL_BIT_VEGETATION) != 0) || (obj_mask == G_BUFFER_OBJECT_MASK_GRASS);

    float dist_fade = 1.0f - smoothstep(45.0f, 95.0f, center_depth);
    // CRITICAL layering fix: SSILVB runs after FogPS -> compute exact fog transmittance & inscatter
    // so AO darkens ONLY the unfogged surface (never fog inscatter!) and GI fades behind fog!
    float3 world_pos = PixelToWorldPosition(full_coord, dev_depth);
    float fog_vis;
    float3 fog_inscatter;
    ComputeSceneFogExact(world_pos, fog_vis, fog_inscatter);
    float eff_fade = dist_fade * fog_vis * (1.0f - smoothstep(0.01f, 0.05f, hw_mask));

    float shadow_factor = _ao_shadow_interior_mask.Load(int3(full_coord, 0)).y;
    float ao_sun_relief = lerp(1.0f, 0.72f, saturate(shadow_factor));
    // Crisp, calibrated contact AO (replaces vanilla SSAO cleanly with zero halos!)
    float ao_curve = pow(saturate(vbao), 1.45f);
    float ao_mult = lerp(1.0f, ao_curve, saturate(ssilvb_ao_strength * 1.25f) * ao_sun_relief * eff_fade);

    float3 albedo_lin = is_forward_skin
        ? float3(0.35f, 0.22f, 0.16f)
        : pow(max(_g_buffer_albedo_translucency.Load(int3(full_coord, 0)).rgb, 0.0f), 2.2f);
    float3 mb_a = 2.0404f * albedo_lin - 0.3324f;
    float3 mb_b = -4.7951f * albedo_lin + 0.6417f;
    float3 mb_c = 2.7552f * albedo_lin + 0.6903f;
    float3 multi_bounce_ao = max(ao_mult.xxx, ((ao_mult * mb_a + mb_b) * ao_mult + mb_c) * ao_mult);
    float3 final_ao = lerp(ao_mult.xxx, saturate(multi_bounce_ao), saturate(ssilvb_multi_bounce * 0.55f));

    // Preserve bright open faces & sunlit foliage, while giving deep recessed cavities under hoods/helmets rich clean shadow!
    float skin_hood_cavity = smoothstep(0.76f, 0.34f, vbao);
    float skin_ao_weight = lerp(0.20f, 0.64f, skin_hood_cavity);
    float ao_surface_weight = is_forward_skin ? skin_ao_weight : (is_vegetation ? 0.42f : 1.0f);
    float3 applied_ao = lerp(1.0f, final_ao, ao_surface_weight);

    // Luminous, color-accurate Multi-Bounce VBGI diffuse bounce (desaturate slightly on faces so red hoods don't paint faces neon orange!)
    float3 gi_albedo = max(albedo_lin, float3(0.08f, 0.08f, 0.08f));
    float3 skin_gi_irrad = lerp(gi_irrad, Luminance(gi_irrad).xxx, 0.35f);
    float3 eff_gi_irrad = is_forward_skin ? skin_gi_irrad : gi_irrad;
    float3 gi_bounce = eff_gi_irrad * gi_albedo * (ssilvb_gi_intensity * (is_forward_skin ? 0.35f : (is_vegetation ? 1.15f : 1.55f)) * eff_fade);

    if (ssilvb_debug_view == 1)
    {
        hdr_scene_out[thread_id.xy] = max(0.0f, gi_irrad * max(ssilvb_gi_intensity, 0.1f) * 1.6f);
        return;
    }

    float3 safe_fog_ins = min(fog_inscatter, hdr_col);
    float3 out_col = hdr_col * applied_ao + safe_fog_ins * (1.0f - applied_ao) + gi_bounce;
    hdr_scene_out[thread_id.xy] = max(0.0f, out_col);
}
