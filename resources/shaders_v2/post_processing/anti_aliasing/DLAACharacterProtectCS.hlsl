#include "GameData.hlsli"
#include "CustomData.hlsli"
#include "GBuffer.hlsli"
#include "Common.hlsli"

// Post-DLAA Character & HairWorks Texture Protection Pass:
// Witcher 3 1.32 does NOT output skinned/bone motion vectors for characters, and HairWorks does not write
// G-buffer depth/MVs. Just like BlitzFX TAA (which sets alpha=0 on STENCIL_BIT_CHARACTER), this pass keeps
// 100% pure NVIDIA DLAA on the entire world, haircards, and character outer silhouettes while preserving
// razor-sharp, zero-blur current-frame detail on interior armor/chainmail/skin & HairWorks fur/hair!

Texture2D<float4> dlaa_color_in : register(t50);
Texture2D<float4> curr_color_in : register(t51);
Texture2D<float2> dlaa_velocity_in : register(t52);
Texture2D<float> _hairworks_mask;

RWTexture2D<float4> dlaa_resolved_out : register(u0);

float PerceptualLuma(float3 c)
{
    float l = max(Luminance(c), 0.0f);
    return sqrt(l / (1.0f + l));
}

// Lightweight single-pass SMAA-style edge-aware morphological AA for non-DLSS character & HairWorks pixels.
// Eliminates jagged staircase edges along armor/strap/hair contours without smearing motion or blurring pores/chainmail.
float3 ApplyCharacterMorphologicalAA(int2 c_pos, int2 max_c, float3 center_col, bool is_hairworks, uint char_mask)
{
    float3 c_nw = SafeHdr(curr_color_in.Load(int3(clamp(c_pos + int2(-1, -1), int2(0, 0), max_c), 0)).rgb);
    float3 c_n  = SafeHdr(curr_color_in.Load(int3(clamp(c_pos + int2( 0, -1), int2(0, 0), max_c), 0)).rgb);
    float3 c_ne = SafeHdr(curr_color_in.Load(int3(clamp(c_pos + int2( 1, -1), int2(0, 0), max_c), 0)).rgb);
    float3 c_w  = SafeHdr(curr_color_in.Load(int3(clamp(c_pos + int2(-1,  0), int2(0, 0), max_c), 0)).rgb);
    float3 c_e  = SafeHdr(curr_color_in.Load(int3(clamp(c_pos + int2( 1,  0), int2(0, 0), max_c), 0)).rgb);
    float3 c_sw = SafeHdr(curr_color_in.Load(int3(clamp(c_pos + int2(-1,  1), int2(0, 0), max_c), 0)).rgb);
    float3 c_s  = SafeHdr(curr_color_in.Load(int3(clamp(c_pos + int2( 0,  1), int2(0, 0), max_c), 0)).rgb);
    float3 c_se = SafeHdr(curr_color_in.Load(int3(clamp(c_pos + int2( 1,  1), int2(0, 0), max_c), 0)).rgb);

    float l_nw = PerceptualLuma(c_nw);
    float l_n  = PerceptualLuma(c_n);
    float l_ne = PerceptualLuma(c_ne);
    float l_w  = PerceptualLuma(c_w);
    float l_c  = PerceptualLuma(center_col);
    float l_e  = PerceptualLuma(c_e);
    float l_sw = PerceptualLuma(c_sw);
    float l_s  = PerceptualLuma(c_s);
    float l_se = PerceptualLuma(c_se);

    float l_min = min(l_c, min(min(min(l_n, l_s), min(l_w, l_e)), min(min(l_nw, l_ne), min(l_sw, l_se))));
    float l_max = max(l_c, max(max(max(l_n, l_s), max(l_w, l_e)), max(max(l_nw, l_ne), max(l_sw, l_se))));
    float l_range = l_max - l_min;

    if (l_range < max(0.032f, l_max * 0.09f))
    {
        return center_col;
    }

    float edge_h = abs(l_nw + l_ne - 2.0f * l_n) + 2.0f * abs(l_w + l_e - 2.0f * l_c) + abs(l_sw + l_se - 2.0f * l_s);
    float edge_v = abs(l_nw + l_sw - 2.0f * l_w) + 2.0f * abs(l_n + l_s - 2.0f * l_c) + abs(l_ne + l_se - 2.0f * l_e);
    bool is_horiz = (edge_h >= edge_v);

    float l_neg = is_horiz ? l_n : l_w;
    float l_pos = is_horiz ? l_s : l_e;
    float grad_neg = abs(l_neg - l_c);
    float grad_pos = abs(l_pos - l_c);
    bool choose_pos = (grad_pos >= grad_neg);

    int2 step_perp = is_horiz ? int2(0, choose_pos ? 1 : -1) : int2(choose_pos ? 1 : -1, 0);
    int2 step_tan  = is_horiz ? int2(1, 0) : int2(0, 1);

    int2 perp_coord = clamp(c_pos + step_perp, int2(0, 0), max_c);
    if (!is_hairworks)
    {
        uint s_perp = _g_buffer_stencil.Load(int3(perp_coord, 0)).y;
        if ((s_perp & char_mask) == 0u)
        {
            return center_col;
        }
    }

    float l_other = choose_pos ? l_pos : l_neg;
    float l_mid = 0.5f * (l_c + l_other);
    float grad_thresh = 0.25f * max(grad_pos, grad_neg);

    float dist_neg = 5.0f;
    float dist_pos = 5.0f;
    float end_neg = 0.0f;
    float end_pos = 0.0f;

    [unroll]
    for (int i = 1; i <= 5; i++)
    {
        int2 pn = clamp(c_pos - step_tan * i, int2(0, 0), max_c);
        int2 pn_o = clamp(pn + step_perp, int2(0, 0), max_c);
        float lp = 0.5f * (PerceptualLuma(SafeHdr(curr_color_in.Load(int3(pn, 0)).rgb))
                         + PerceptualLuma(SafeHdr(curr_color_in.Load(int3(pn_o, 0)).rgb)));
        float d = lp - l_mid;
        if (abs(d) >= grad_thresh)
        {
            dist_neg = (float)i;
            end_neg = d;
            break;
        }
    }

    [unroll]
    for (int j = 1; j <= 5; j++)
    {
        int2 pp = clamp(c_pos + step_tan * j, int2(0, 0), max_c);
        int2 pp_o = clamp(pp + step_perp, int2(0, 0), max_c);
        float lp = 0.5f * (PerceptualLuma(SafeHdr(curr_color_in.Load(int3(pp, 0)).rgb))
                         + PerceptualLuma(SafeHdr(curr_color_in.Load(int3(pp_o, 0)).rgb)));
        float d = lp - l_mid;
        if (abs(d) >= grad_thresh)
        {
            dist_pos = (float)j;
            end_pos = d;
            break;
        }
    }

    float end_closer = (dist_neg <= dist_pos) ? end_neg : end_pos;
    bool good_span = ((end_closer < 0.0f) != ((l_c - l_mid) < 0.0f));
    float edge_blend = good_span
        ? saturate(0.5f - min(dist_neg, dist_pos) / max(dist_neg + dist_pos, 1.0f)) * 0.85f
        : 0.0f;

    float l_avg = (2.0f * (l_n + l_s + l_w + l_e) + (l_nw + l_ne + l_sw + l_se)) * (1.0f / 12.0f);
    float subpix = saturate(abs(l_avg - l_c) / max(l_range, 1e-4f));
    subpix = smoothstep(0.0f, 1.0f, subpix);
    float subpix_blend = subpix * subpix * (is_hairworks ? 0.30f : 0.38f);

    float blend_w = max(edge_blend, subpix_blend);
    float3 other_col = SafeHdr(curr_color_in.Load(int3(perp_coord, 0)).rgb);
    return lerp(center_col, other_col, blend_w);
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

    int2 c_pos = int2(thread_id.xy);
    int3 coord = int3(c_pos, 0);
    int2 max_c = int2((int)width - 1, (int)height - 1);
    uint char_mask = STENCIL_BIT_CHARACTER | STENCIL_BIT_CHARACTER_HAIR_SKIN;

    float3 dlaa_col = SafeHdr(dlaa_color_in.Load(coord).rgb);
    float hw_mask = _hairworks_mask.Load(coord);

    // Protect HairWorks fur & hair strands from being smeared by distant background MVs, with lightweight SMAA
    [branch]
    if (hw_mask > 0.05f)
    {
        float3 curr_hw = SafeHdr(curr_color_in.Load(coord).rgb);
        float3 aa_hw = ApplyCharacterMorphologicalAA(c_pos, max_c, curr_hw, true, char_mask);
        float hw_w = smoothstep(0.05f, 0.35f, hw_mask);
        dlaa_resolved_out[thread_id.xy] = float4(lerp(dlaa_col, aa_hw, hw_w), 1.0f);
        return;
    }

    uint stencil = _g_buffer_stencil.Load(coord).y;
    uint char_bits = stencil & char_mask;

    [branch]
    if (char_bits == 0u)
    {
        // World, buildings, terrain, foliage, water, sky -> 100% pure NVIDIA DLAA
        dlaa_resolved_out[thread_id.xy] = float4(dlaa_col, 1.0f);
        return;
    }

    uint obj_mask = DecodeGBufferObjectMask(_g_buffer_specular_mask.Load(coord).w);
    if (obj_mask == G_BUFFER_OBJECT_MASK_HAIR)
    {
        // Haircards benefit from DLAA anti-aliasing
        dlaa_resolved_out[thread_id.xy] = float4(dlaa_col, 1.0f);
        return;
    }

    float3 curr_col = SafeHdr(curr_color_in.Load(coord).rgb);

    // Check ONLY the 4-connected OUTER silhouette (character vs non-character world).
    // Never trigger on internal armor straps, shoulder pads, belts or scabbards!
    uint s_l = _g_buffer_stencil.Load(int3(clamp(c_pos + int2(-1,  0), int2(0, 0), max_c), 0)).y;
    uint s_r = _g_buffer_stencil.Load(int3(clamp(c_pos + int2( 1,  0), int2(0, 0), max_c), 0)).y;
    uint s_u = _g_buffer_stencil.Load(int3(clamp(c_pos + int2( 0, -1), int2(0, 0), max_c), 0)).y;
    uint s_d = _g_buffer_stencil.Load(int3(clamp(c_pos + int2( 0,  1), int2(0, 0), max_c), 0)).y;
    bool is_outer_silhouette = ((s_l & char_mask) == 0u) || ((s_r & char_mask) == 0u)
                            || ((s_u & char_mask) == 0u) || ((s_d & char_mask) == 0u);

    if (is_outer_silhouette)
    {
        // Keep DLAA anti-aliasing along character outer silhouettes with soft 3x3 clamp against ghosting
        float2 mv_pixels = dlaa_velocity_in.Load(coord);
        float mv_len = length(mv_pixels);
        float3 c_min = curr_col;
        float3 c_max = curr_col;
        [unroll]
        for (int dy = -1; dy <= 1; dy++)
        {
            [unroll]
            for (int dx = -1; dx <= 1; dx++)
            {
                if (dx == 0 && dy == 0) continue;
                int2 sc = clamp(c_pos + int2(dx, dy), int2(0, 0), max_c);
                float3 nc = SafeHdr(curr_color_in.Load(int3(sc, 0)).rgb);
                c_min = min(c_min, nc);
                c_max = max(c_max, nc);
            }
        }
        float clamp_w = smoothstep(0.15f, 1.00f, mv_len);
        float3 clamped_dlaa = lerp(dlaa_col, clamp(dlaa_col, c_min, c_max), clamp_w);
        if (clamp_w > 0.25f)
        {
            float3 aa_sil = ApplyCharacterMorphologicalAA(c_pos, max_c, curr_col, true, char_mask);
            clamped_dlaa = lerp(clamped_dlaa, aa_sil, clamp_w * 0.35f);
        }
        dlaa_resolved_out[thread_id.xy] = float4(clamped_dlaa, 1.0f);
        return;
    }

    // Interior character surface (chainmail, armor, leather, cloth, weapons, skin):
    // Apply lightweight SMAA-style edge-aware AA while preserving crisp textures & zero temporal ghosting
    float3 aa_char = ApplyCharacterMorphologicalAA(c_pos, max_c, curr_col, false, char_mask);
    float mv_len = length(dlaa_velocity_in.Load(coord));
    float curr_luma = Luminance(curr_col);
    float dlaa_luma = Luminance(dlaa_col);
    float rel_diff = abs(curr_luma - dlaa_luma) / max(curr_luma, 0.04f);

    // Only keep tiny 15% DLAA smoothing when completely locked stationary AND luminance matches closely
    float still_match = (1.0f - smoothstep(0.01f, 0.08f, mv_len)) * (1.0f - smoothstep(0.015f, 0.05f, rel_diff));
    float3 final_col = lerp(aa_char, dlaa_col, still_match * 0.15f);

    dlaa_resolved_out[thread_id.xy] = float4(final_col, 1.0f);
}
