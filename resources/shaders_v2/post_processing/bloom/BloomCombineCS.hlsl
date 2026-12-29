#include "Common.hlsli"
#include "GameData.hlsli"
#include "BloomCommon.hlsli"
#include "CustomData.hlsli"
#include "GBuffer.hlsli"

Texture2D<float3> _underwater_fog_transmittance_texture;

Texture2D<float> _bloom_intensity_tex : register(t50);

Texture2D<float3> bloomed_hdr_scene : register(t51);
Texture2D<float3> hdr_scene : register(t52);

RWTexture2D<float3> result : register(u0);

SamplerState _linear_sampler;

[numthreads(8, 8, 1)]
void CSMain( uint3 thread_id : SV_DispatchThreadID )
{
    float2 uv = ThreadIdToTexCoord(thread_id.xy, screenDimensions.zw);
	
    float3 bloomed_hdr_color = SafeHdr(BloomUpsample(bloomed_hdr_scene, uv, source_texture_size.zw));

    float3 hdr_color = hdr_scene.Load(int3(thread_id.xy, 0));

	// fake diffusion in dense fog
    //float bloom_intensity = _bloom_intensity_tex.Load(int3(thread_id.xy, 0));

    float3 underwater_fog_transmittance = _underwater_fog_transmittance_texture.Load(int3(thread_id.xy, 0));
    float underwater_fog_diffusion = (1 - Luminance(underwater_fog_transmittance)) * underwater_fog_diffusion_scale;

    float bloom_intensity = max(bloom_scattering, underwater_fog_diffusion);

    // Stage 2: E3 Griffin Hunt selective specular bloom lift on sunlit terrain, wet mud & grass glints (tasteful, never hazy)
    if (enable_e3_glossy_ground && e3_ground_bloom_boost > 0.001f)
    {
        uint stencil_mask = _g_buffer_stencil.Load(int3(thread_id.xy, 0)).y;
        uint obj_mask = DecodeGBufferObjectMask(_g_buffer_specular_mask.Load(int3(thread_id.xy, 0)).w);
        if (((stencil_mask & STENCIL_BIT_TERRAIN) != 0) || (obj_mask == G_BUFFER_OBJECT_MASK_GRASS))
        {
            float bloom_luma = Luminance(bloomed_hdr_color);
            float highlight = smoothstep(1.10f, 3.20f, bloom_luma);
            float grass_bonus = (obj_mask == G_BUFFER_OBJECT_MASK_GRASS) ? 1.15f : 1.0f;
            bloom_intensity = saturate(bloom_intensity + e3_ground_bloom_boost * 0.055f * highlight * grass_bonus);
        }
    }

    // E3 Jimenez Energy-Conserving Soft-Knee Bloom Shaping:
    // Targets genuine bright highlights (sun, fire, torches, specular glints) without blowing out sky/walls or washing out contrast!
    [branch]
    if (enable_e3_bloom_shaping)
    {
        float b_luma = max(Luminance(bloomed_hdr_color), 1e-5f);
        float eff_threshold = e3_bloom_threshold * 1.65f;
        float knee = max(e3_bloom_knee, 0.05f);
        float soft = clamp(b_luma - eff_threshold + knee, 0.0f, 2.0f * knee);
        float soft_contrib = (soft * soft) / (4.0f * knee + 1e-5f);
        float contrib = max(soft_contrib, b_luma - eff_threshold) / b_luma;

        // Soft highlight compression prevents extreme sun/fire spikes from turning into blinding blobs
        float3 e3_halo = bloomed_hdr_color * saturate(contrib);
        float halo_luma = Luminance(e3_halo);
        e3_halo *= rcp(1.0f + halo_luma * 0.12f);

        float base_scatter = bloom_intensity * 0.18f;
        hdr_color = lerp(hdr_color, bloomed_hdr_color, base_scatter) + e3_halo * (bloom_intensity * 0.58f);
    }
    else
    {
        hdr_color = lerp(hdr_color, bloomed_hdr_color, bloom_intensity * 0.65f);
    }

    result[thread_id.xy] = hdr_color;
}