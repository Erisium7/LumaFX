#include "GameData.hlsli"
#include "CustomData.hlsli"
#include "GBuffer.hlsli"
#include "Common.hlsli"
#include "Noise.hlsli"

// Combined Single-Pass:
// 1. Subtle Heat Haze Refraction rising above bright HDR flames (torches, campfires, Igni, forges)
// 2. E3 "Burning" Fiery Witcher Senses Glow (strictly true HDR emissive clues, never NPC clothes/hoods/Roach!)
Texture2D<float3> hdr_in : register(t50);
RWTexture2D<float3> hdr_out : register(u0);

SamplerState _linear_sampler;

float DetectFireHeat(float3 c)
{
    // High-HDR warm flame signature (R >> B, strong orange/gold luminance, excludes cool white sunlight & sky)
    float luma = Luminance(c);
    if (luma < 1.85f)
    {
        return 0.0f;
    }
    float warm_rb = smoothstep(2.10f, 3.8f, c.r / max(c.b, 0.02f));
    float warm_rg = smoothstep(1.10f, 2.3f, c.r / max(c.g, 0.02f));
    float intensity = smoothstep(1.85f, 5.2f, luma);
    return intensity * warm_rb * warm_rg;
}

float DetectWitcherSenseRed(float3 c, uint stencil)
{
    // Never trigger Witcher Senses fire effect on characters, NPC clothes/hoods, faces, or Roach!
    if ((stencil & (STENCIL_BIT_CHARACTER | STENCIL_BIT_CHARACTER_HAIR_SKIN)) != 0)
    {
        return 0.0f;
    }
    // Require genuinely emissive HDR Witcher Senses clue glow (sunlit red cloth/wood/wax stays below R=1.5)
    if (c.r < 1.75f)
    {
        return 0.0f;
    }
    float dom_g = smoothstep(3.40f, 5.2f, c.r / max(c.g, 0.01f));
    float dom_b = smoothstep(5.50f, 8.5f, c.r / max(c.b, 0.01f));
    float br = smoothstep(1.75f, 3.80f, c.r);
    return dom_g * dom_b * br;
}

[numthreads(8, 8, 1)]
void CSMain(uint3 thread_id : SV_DispatchThreadID)
{
    uint width = (uint)screenDimensions.x;
    uint height = (uint)screenDimensions.y;
    if (thread_id.x >= width || thread_id.y >= height)
    {
        return;
    }

    int2 c = int2(thread_id.xy);
    int2 max_c = int2((int)width - 1, (int)height - 1);
    float3 col = SafeHdr(hdr_in.Load(int3(c, 0)));
    float2 uv = ThreadIdToTexCoord(thread_id.xy, screenDimensions.zw);
    uint center_stencil = _g_buffer_stencil.Load(int3(c, 0)).y;

    // 1. Heat Haze above strong fire sources (depth-tested so background candles NEVER distort foreground arms/sleeves!)
    [branch]
    if (enable_heat_haze && heat_haze_strength > 0.005f)
    {
        float d_curr = DeviceToSceneDepth(_g_buffer_depth.Load(int3(c, 0)));
        int2 c1 = min(c + int2(0, 7), max_c);
        int2 c2 = min(c + int2(0, 17), max_c);
        int2 c3 = min(c + int2(0, 30), max_c);

        float d1 = DeviceToSceneDepth(_g_buffer_depth.Load(int3(c1, 0)));
        float d2 = DeviceToSceneDepth(_g_buffer_depth.Load(int3(c2, 0)));
        float d3 = DeviceToSceneDepth(_g_buffer_depth.Load(int3(c3, 0)));

        // Only allow heat from a flame that is in front of or at the same depth as the pixel (never behind foreground sleeves!)
        float vis1 = (d1 <= d_curr + 0.35f) ? 1.0f : 0.0f;
        float vis2 = (d2 <= d_curr + 0.35f) ? 1.0f : 0.0f;
        float vis3 = (d3 <= d_curr + 0.35f) ? 1.0f : 0.0f;

        float h1 = DetectFireHeat(SafeHdr(hdr_in.Load(int3(c1, 0)))) * vis1;
        float h2 = DetectFireHeat(SafeHdr(hdr_in.Load(int3(c2, 0)))) * vis2;
        float h3 = DetectFireHeat(SafeHdr(hdr_in.Load(int3(c3, 0)))) * vis3;
        float heat = max(max(h1 * 0.92f, h2 * 1.00f), h3 * 0.58f);

        if (heat > 0.02f)
        {
            float t = game_time * 9.5f;
            float wave_x = sin(uv.y * 190.0f + t) * cos(uv.x * 110.0f - t * 0.65f);
            float wave_y = cos(uv.y * 145.0f + t * 1.25f) * 0.45f;
            float2 disp = float2(wave_x, wave_y) * (screenDimensions.zw * 2.0f * heat * heat_haze_strength);

            int2 sc = clamp(c + int2(round(disp * screenDimensions.xy)), int2(0, 0), max_c);
            float d_samp = DeviceToSceneDepth(_g_buffer_depth.Load(int3(sc, 0)));
            if (abs(d_curr - d_samp) < max(d_curr * 0.25f, 0.8f))
            {
                col = SafeHdr(hdr_in.SampleLevel(_linear_sampler, saturate(uv + disp), 0));
            }
        }
    }

    // 2. E3 "Burning" Fiery Witcher Senses Glow (non-character HDR clues only, organic noise — zero polka-dot grids!)
    [branch]
    if (enable_e3_senses_fire && e3_senses_fire_strength > 0.005f
        && (center_stencil & (STENCIL_BIT_CHARACTER | STENCIL_BIT_CHARACTER_HAIR_SKIN)) == 0)
    {
        float sense_c = DetectWitcherSenseRed(col, center_stencil);
        int2 cb1 = min(c + int2(0, 4), max_c);
        float sense_b1 = DetectWitcherSenseRed(SafeHdr(hdr_in.Load(int3(cb1, 0))), _g_buffer_stencil.Load(int3(cb1, 0)).y);
        float sense_aura = max(sense_c, sense_b1 * 0.82f);
        if (sense_aura > 0.02f)
        {
            int2 cb2 = min(c + int2(0, 8), max_c);
            int2 cl  = max(c + int2(-3, 2), int2(0, 0));
            int2 cr  = min(c + int2(3, 2), max_c);
            float sense_b2 = DetectWitcherSenseRed(SafeHdr(hdr_in.Load(int3(cb2, 0))), _g_buffer_stencil.Load(int3(cb2, 0)).y);
            float sense_l  = DetectWitcherSenseRed(SafeHdr(hdr_in.Load(int3(cl, 0))), _g_buffer_stencil.Load(int3(cl, 0)).y);
            float sense_r  = DetectWitcherSenseRed(SafeHdr(hdr_in.Load(int3(cr, 0))), _g_buffer_stencil.Load(int3(cr, 0)).y);
            sense_aura = max(sense_aura, max(sense_b2 * 0.50f, max(sense_l, sense_r) * 0.60f));
        }
        if (sense_aura > 0.05f)
        {
            float ft = game_time * 3.8f;
            float n1 = SimplexNoise2D(uv * float2(42.0f, 26.0f) + float2(0.0f, ft)) * 0.5f + 0.5f;
            float n2 = SimplexNoise2D(uv * float2(96.0f, 64.0f) + float2(ft * 0.35f, ft * 1.4f)) * 0.5f + 0.5f;
            float flame_flicker = 0.78f + 0.22f * n1;
            float ember_wisp = smoothstep(0.62f, 0.92f, n2);

            float3 fire_core = float3(1.55f, 0.48f, 0.06f);
            float3 fire_wisp = float3(1.15f, 0.18f, 0.02f);
            float3 fire_tint = lerp(fire_wisp, fire_core, saturate(sense_c * 0.70f + ember_wisp * 0.45f));

            col += fire_tint * (sense_aura * flame_flicker * (0.34f + 0.22f * ember_wisp) * e3_senses_fire_strength);
        }
    }

    hdr_out[thread_id.xy] = max(0.0f, col);
}
