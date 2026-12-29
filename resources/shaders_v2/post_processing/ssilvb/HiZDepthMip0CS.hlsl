#include "GameData.hlsli"
#include "GBuffer.hlsli"
#include "Common.hlsli"
#include "RainWetnessCommon.hlsli"

// Shared Mip0 Builder: writes Hi-Z min/max linear depth, compact Half-Res (octNormal.xy, linearDepth, effRoughness),
// and L2-cached Half-Res Previous HDR Radiance in ONE fast pass (used by SSILVB, Hi-Z SSR, and Local Light PCSS!)
Texture2D<float3> _previous_frame_raw_hdr_buffer;

RWTexture2D<float2> hiz_mip0_out : register(u0);
RWTexture2D<float4> half_normal_depth_out : register(u1);
RWTexture2D<float3> half_radiance_out : register(u2);

[numthreads(8, 8, 1)]
void CSMain(uint3 thread_id : SV_DispatchThreadID)
{
    uint half_w = max(1u, (uint)screenDimensions.x >> 1);
    uint half_h = max(1u, (uint)screenDimensions.y >> 1);
    if (thread_id.x >= half_w || thread_id.y >= half_h)
    {
        return;
    }

    int2 base = int2(thread_id.xy) * 2;
    int2 max_c = int2(screenDimensions.xy) - 1;

    int2 c00 = min(base + int2(0, 0), max_c);
    int2 c10 = min(base + int2(1, 0), max_c);
    int2 c01 = min(base + int2(0, 1), max_c);
    int2 c11 = min(base + int2(1, 1), max_c);

    float dev00 = _g_buffer_depth.Load(int3(c00, 0));
    float d00 = DeviceToSceneDepth(dev00);
    float d10 = DeviceToSceneDepth(_g_buffer_depth.Load(int3(c10, 0)));
    float d01 = DeviceToSceneDepth(_g_buffer_depth.Load(int3(c01, 0)));
    float d11 = DeviceToSceneDepth(_g_buffer_depth.Load(int3(c11, 0)));

    float d_min = min(min(d00, d10), min(d01, d11));
    float d_max = max(max(d00, d10), max(d01, d11));
    hiz_mip0_out[thread_id.xy] = float2(d_min, d_max);

    // Compact half-res normal + depth + effective roughness (includes Rain Wetness & Puddles so Hi-Z SSR reflects them!)
    float4 nr = _g_buffer_normal_roughness.Load(int3(c00, 0));
    float3 normal_ws = DecompressGBufferNormal(nr.xyz);
    float roughness = nr.w;

    float inv_d = dev00 * cameraDepthRange.x + cameraDepthRange.y;
    if (inv_d < 0.9999f && enable_rain_wetness && dynamic_rain_wetness > 0.005f)
    {
        uint st = _g_buffer_stencil.Load(int3(c00, 0)).y;
        bool is_char_or_veg = ((st & (STENCIL_BIT_CHARACTER | STENCIL_BIT_CHARACTER_HAIR_SKIN | STENCIL_BIT_VEGETATION)) != 0);
        if (!is_char_or_veg)
        {
            float ext = _ao_shadow_interior_mask.Load(int3(c00, 0)).z;
            if (ext > 0.25f)
            {
                float3 wp = PixelToWorldPosition(c00, dev00);
                float wet = saturate(dynamic_rain_wetness * rain_wetness_strength) * smoothstep(0.25f, 0.70f, ext);
                float puddle = ComputeRainPuddleMask(wp, normal_ws, ext, dynamic_rain_wetness);
                // Wet surfaces become glossier; puddles become mirror-smooth with animated rain ripples!
                roughness = lerp(roughness, roughness * 0.42f, wet * smoothstep(0.45f, 0.85f, normal_ws.z));
                roughness = lerp(roughness, 0.045f, puddle);
                if (puddle > 0.05f)
                {
                    float2 rip = ComputeRainPuddleRippleOffset(wp, d00);
                    normal_ws = normalize(lerp(normal_ws, normalize(float3(rip.x, rip.y, 1.0f)), puddle));
                }
            }
        }
    }

    float2 oct_n = OctEncodeNormal(normal_ws);
    half_normal_depth_out[thread_id.xy] = float4(oct_n.x, oct_n.y, d00, roughness);

    // Downsample previous frame HDR radiance (2x2 box with soft firefly clamp) for L2-cached GI & SSR
    float3 r00 = SafeHdr(_previous_frame_raw_hdr_buffer.Load(int3(c00, 0)));
    float3 r10 = SafeHdr(_previous_frame_raw_hdr_buffer.Load(int3(c10, 0)));
    float3 r01 = SafeHdr(_previous_frame_raw_hdr_buffer.Load(int3(c01, 0)));
    float3 r11 = SafeHdr(_previous_frame_raw_hdr_buffer.Load(int3(c11, 0)));
    float3 avg_rad = (r00 + r10 + r01 + r11) * 0.25f;
    float lum = Luminance(avg_rad);
    if (lum > 10.0f)
    {
        avg_rad *= (10.0f / lum);
    }
    half_radiance_out[thread_id.xy] = avg_rad;
}
