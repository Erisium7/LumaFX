#include "GameData.hlsli"
#include "CustomData.hlsli"
#include "GBuffer.hlsli"
#include "Common.hlsli"
#include "Noise.hlsli"
#include "RainWetnessCommon.hlsli"

// World-Space Dual-Range SSILVB (Horizon-Based Screen-Space GI + Halo-Free Local Contact AO)
// Operates 100% in Witcher 3 World Space (zero worldToView / projectionMatrix axis-sign mismatch!)
//   - Contact AO range:  0.85m .. 2.4m (tight, crisp crevices with foreground plank halo rejection)
//   - GI Bounce range:   5.0m  .. 14.0m (room / courtyard / cliff-scale indirect color bounce)
Texture2D<float2> hiz_mip0 : register(t50);
Texture2D<float2> hiz_mip1 : register(t51);
Texture2D<float2> hiz_mip2 : register(t52);
Texture2D<float2> hiz_mip3 : register(t53);
Texture2D<float4> half_normal_depth : register(t54);
Texture2D<float3> half_radiance : register(t55);

RWTexture2D<float4> ssilvb_raw_out : register(u0);

SamplerState _linear_sampler;
SamplerState _point_sampler;

#define SSILVB_NUM_SLICES 3
#define SSILVB_STEPS_PER_SIDE 8

float3 ReconstructWorldPosFromUvDepth(float2 uv, float linear_depth, float3 cam_pos, float3 cam_fwd)
{
    float2 ndc = uv * float2(2.0f, -2.0f) + float2(-1.0f, 1.0f);
    float3 ray = normalize(NdcToWorldPosition(float3(ndc, 0.5f)) - cam_pos);
    float cos_cam = max(dot(ray, cam_fwd), 0.12f);
    return cam_pos + ray * (linear_depth / cos_cam);
}

float SampleHiZDepth(float2 uv, float r_px)
{
    // Exact point-sampled depth near center + tile-spread guard on coarser mips so thin wooden planks,
    // fences & Geralt's sword NEVER dilate into thick dark halo walls!
    if (r_px < 10.0f)
    {
        return half_normal_depth.SampleLevel(_point_sampler, uv, 0).z;
    }
    if (r_px < 26.0f)
    {
        float2 hz1 = hiz_mip1.SampleLevel(_point_sampler, uv, 0);
        if ((hz1.y - hz1.x) > max(hz1.x * 0.22f, 0.30f))
        {
            return hz1.y;
        }
        return lerp(hz1.x, hz1.y, 0.55f);
    }
    float2 hz2 = hiz_mip2.SampleLevel(_point_sampler, uv, 0);
    if ((hz2.y - hz2.x) > max(hz2.x * 0.22f, 0.30f))
    {
        return hz2.y;
    }
    return lerp(hz2.x, hz2.y, 0.65f);
}

[numthreads(8, 8, 1)]
void CSMain(uint3 thread_id : SV_DispatchThreadID)
{
    uint half_w = max(1u, (uint)screenDimensions.x >> 1);
    uint half_h = max(1u, (uint)screenDimensions.y >> 1);
    if (thread_id.x >= half_w || thread_id.y >= half_h)
    {
        return;
    }

    float4 hnd = half_normal_depth.Load(int3(thread_id.xy, 0));
    float center_depth = hnd.z;

    [branch]
    // Match SSILVBCompositeCS fadeout (95m) -> skips distant mountains/sky completely!
    if (center_depth >= 95.0f || center_depth <= 0.05f)
    {
        ssilvb_raw_out[thread_id.xy] = float4(0.0f, 0.0f, 0.0f, 1.0f);
        return;
    }

    int2 center_full_coord = min(int2(thread_id.xy) * 2, int2(screenDimensions.xy) - 1);
    float center_dev_depth = _g_buffer_depth.Load(int3(center_full_coord, 0));
    float3 center_pos_ws = PixelToWorldPosition(center_full_coord, center_dev_depth);

    float3 cam_pos = cameraPosition.xyz;
    float3 cam_fwd = normalize(NdcToWorldPosition(float3(0.0f, 0.0f, 0.5f)) - cam_pos);
    float3 view_dir_ws = normalize(cam_pos - center_pos_ws);

    // Exact world-space normal (zero view-matrix handedness/transpose bugs!)
    float3 normal_ws = normalize(OctDecodeNormal(hnd.xy));
    if (dot(normal_ws, view_dir_ws) < 0.02f)
    {
        normal_ws = normalize(normal_ws + view_dir_ws * (0.04f - dot(normal_ws, view_dir_ws)));
    }

    uint center_stencil = _g_buffer_stencil.Load(int3(center_full_coord, 0)).y;
    bool center_is_char = (center_stencil & (STENCIL_BIT_CHARACTER | STENCIL_BIT_CHARACTER_HAIR_SKIN)) != 0;

    float2 half_rcp = float2(1.0f / (float)half_w, 1.0f / (float)half_h);
    float2 center_uv = ThreadIdToTexCoord(thread_id.xy, half_rcp);
    float2 aspect_rcp = screenDimensions.zw;

    // Dual-range world-space radii: tight halo-free AO + wide RTGI-style color bounce
    float ao_radius = clamp(ssilvb_radius * 1.15f, 0.85f, 2.4f);
    float gi_radius = clamp(ssilvb_radius * 5.5f, 5.0f, 14.0f);
    float proj_scale = 0.5f * abs(projectionMatrix[1][1]) * screenDimensions.y;
    float max_radius_px = clamp((gi_radius * proj_scale) / max(center_depth, 0.5f), 28.0f, 220.0f);

    float ao_radius_sq = ao_radius * ao_radius;
    float gi_radius_sq = gi_radius * gi_radius;
    float inv_ao_radius = 1.0f / ao_radius;
    float inv_gi_radius = 1.0f / gi_radius;

    float4 bn = GetAnimatedBlueNoiseRepeat(int2(thread_id.xy), 32);
    float phi_base = bn.x * PI;
    float step_jitter = bn.y;

    float3 gi_accum = 0.0f;
    float ao_accum = 0.0f;

    [loop]
    for (int s = 0; s < SSILVB_NUM_SLICES; s++)
    {
        float phi = phi_base + ((float)s * (PI / (float)SSILVB_NUM_SLICES));
        float sn, cs;
        sincos(phi, sn, cs);
        float2 slice_dir_ss = float2(cs, sn);

        [loop]
        for (int side = -1; side <= 1; side += 2)
        {
            float2 step_dir = slice_dir_ss * ((float)side * aspect_rcp);

            float max_ao_sin = 0.08f;
            float max_gi_sin = 0.04f;
            float side_ao = 0.0f;

            [loop]
            for (int step_idx = 0; step_idx < SSILVB_STEPS_PER_SIDE; step_idx++)
            {
                float t = ((float)step_idx + step_jitter) * (1.0f / (float)SSILVB_STEPS_PER_SIDE);
                // Quadratic radial distribution: dense samples near contacts, long reach for wide GI bounce!
                float r_px = max(2.0f, (t * t * 0.85f + t * 0.15f) * max_radius_px);

                float2 sample_uv = center_uv + step_dir * r_px;
                if (any(sample_uv <= 0.002f) || any(sample_uv >= 0.998f))
                {
                    break;
                }

                float sample_depth = SampleHiZDepth(sample_uv, r_px);
                if (sample_depth >= far_plane * 0.96f || sample_depth <= 0.05f)
                {
                    continue;
                }

                float3 sample_pos_ws = ReconstructWorldPosFromUvDepth(sample_uv, sample_depth, cam_pos, cam_fwd);
                float3 delta = sample_pos_ws - center_pos_ws;
                float dist_sq = dot(delta, delta);
                if (dist_sq < 1e-4f || dist_sq > gi_radius_sq)
                {
                    continue;
                }

                float inv_dist = rsqrt(dist_sq);
                float dist = dist_sq * inv_dist;
                float3 dir_ws = delta * inv_dist;
                float sin_h = dot(dir_ws, normal_ws);

                // 1) Halo-free local Contact AO accumulator (tight ao_radius)
                if (dist_sq <= ao_radius_sq && sin_h > max_ao_sin)
                {
                    bool skip_char_occluder = false;
                    if (!center_is_char && dist > 0.30f)
                    {
                        int2 s_full = clamp(int2(sample_uv * screenDimensions.xy), int2(0, 0), int2(screenDimensions.xy) - 1);
                        uint s_st = _g_buffer_stencil.Load(int3(s_full, 0)).y;
                        skip_char_occluder = ((s_st & (STENCIL_BIT_CHARACTER | STENCIL_BIT_CHARACTER_HAIR_SKIN)) != 0);
                    }

                    if (!skip_char_occluder)
                    {
                        float fg_jump = center_depth - sample_depth;
                        float fg_ratio = fg_jump / max(dist, 0.20f);
                        float fg_halo_reject = 1.0f - smoothstep(0.32f, 0.78f, fg_ratio) * smoothstep(0.22f, 0.65f, fg_jump);
                        float thick_w = 1.0f - smoothstep(0.28f, 0.85f, fg_jump);
                        float ao_dist_fade = saturate(1.0f - dist * inv_ao_radius);
                        float w_ao = fg_halo_reject * thick_w;

                        side_ao += (sin_h - max_ao_sin) * (ao_dist_fade * ao_dist_fade) * w_ao;
                        max_ao_sin = lerp(max_ao_sin, sin_h, w_ao);
                    }
                }

                // 2) Horizon-Based Screen-Space GI color bounce accumulator (wide gi_radius)
                if (sin_h > max_gi_sin)
                {
                    float prev_gi_sin = max_gi_sin;
                    float d_vis = saturate(sin_h - prev_gi_sin);
                    max_gi_sin = sin_h;

                    float3 sample_hdr = half_radiance.SampleLevel(_linear_sampler, sample_uv, 0);
                    float3 sample_n_ws = OctDecodeNormal(half_normal_depth.SampleLevel(_point_sampler, sample_uv, 0).xy);

                    float facing = saturate(dot(sample_n_ws, -dir_ws) * 0.72f + 0.28f);
                    float gi_falloff = saturate(1.0f - dist * inv_gi_radius);
                    gi_falloff = gi_falloff * gi_falloff;

                    float sin_avg = saturate(0.5f * (prev_gi_sin + sin_h));
                    float weight_gi = d_vis * sin_avg * facing * gi_falloff;
                    gi_accum += sample_hdr * weight_gi;
                }
            }

            ao_accum += saturate(side_ao);
        }
    }

    float final_vbao = saturate(1.0f - (ao_accum / (float)(SSILVB_NUM_SLICES * 2)) * 1.15f);
    float3 final_vbgi = gi_accum * (3.2f / (float)SSILVB_NUM_SLICES);

    ssilvb_raw_out[thread_id.xy] = float4(SafeHdr(final_vbgi), final_vbao);
}
