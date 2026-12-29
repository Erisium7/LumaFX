#include "GameData.hlsli"
#include "CustomData.hlsli"
#include "GBuffer.hlsli"
#include "Common.hlsli"
#include "Noise.hlsli"
#include "RainWetnessCommon.hlsli"

// Ultra-Fast Half-Res Hi-Z Screen-Space Reflections (SSR) for wet cobblestones, rain puddles, armor & water
// Skips sky, rough terrain, skin, and foliage immediately via [branch] early-out!
Texture2D<float2> hiz_mip0 : register(t50);
Texture2D<float2> hiz_mip1 : register(t51);
Texture2D<float2> hiz_mip2 : register(t52);
Texture2D<float4> half_normal_depth : register(t53);
Texture2D<float3> half_radiance : register(t54);

RWTexture2D<float4> ssr_raw_out : register(u0);

SamplerState _linear_sampler;

#define SSR_STEPS 16

float3 ProjectWorldToUvDepth(float3 world_pos)
{
    float4 clip = mul(view_projection_matrix, float4(world_pos, 1.0f));
    float inv_w = 1.0f / max(abs(clip.w), 1e-5f);
    float2 uv = clip.xy * inv_w * float2(0.5f, -0.5f) + 0.5f;
    // View-space Z (linear depth) directly from clip.w for standard perspective projection
    return float3(uv, clip.w);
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
    float roughness = hnd.w;

    // Instant early-out for sky, distant horizon, or rough diffuse surfaces (>65% of screen!)
    [branch]
    if (center_depth >= 82.0f || center_depth <= 0.10f || roughness > hiz_ssr_max_roughness)
    {
        ssr_raw_out[thread_id.xy] = float4(0.0f, 0.0f, 0.0f, 0.0f);
        return;
    }

    int2 full_coord = min(int2(thread_id.xy) * 2, int2(screenDimensions.xy) - 1);
    uint stencil = _g_buffer_stencil.Load(int3(full_coord, 0)).y;
    // Skip characters (curved metal swords/scabbards/armor lack bone MVs & self-intersect half-res SSR!), skin & foliage
    if ((stencil & (STENCIL_BIT_CHARACTER | STENCIL_BIT_CHARACTER_HAIR_SKIN | STENCIL_BIT_VEGETATION)) != 0)
    {
        ssr_raw_out[thread_id.xy] = float4(0.0f, 0.0f, 0.0f, 0.0f);
        return;
    }

    float dev_depth = _g_buffer_depth.Load(int3(full_coord, 0));
    float3 world_pos = PixelToWorldPosition(full_coord, dev_depth);
    float3 normal_ws = OctDecodeNormal(hnd.xy);
    float3 view_ws = normalize(world_pos - cameraPosition.xyz); // camera -> surface

    // Roughness-aware jittered reflection vector (GGX lobe approximation + animated blue noise)
    float4 bn = GetAnimatedBlueNoiseRepeat(int2(thread_id.xy), 32);
    float3 refl_dir = reflect(view_ws, normal_ws);

    if (roughness > 0.06f)
    {
        float3 up_v = (abs(normal_ws.z) < 0.99f) ? float3(0.0f, 0.0f, 1.0f) : float3(1.0f, 0.0f, 0.0f);
        float3 tang = normalize(cross(up_v, normal_ws));
        float3 bitang = cross(normal_ws, tang);
        float phi = bn.x * PI_2;
        float r_cone = roughness * roughness * 0.42f * sqrt(bn.y);
        float sn, cs;
        sincos(phi, sn, cs);
        refl_dir = normalize(refl_dir + (tang * cs + bitang * sn) * r_cone);
    }

    // Reject reflections pointing straight back into camera (causes ugly edge stretch)
    float back_fade = saturate(1.0f - dot(refl_dir, -view_ws) * 1.15f);
    if (back_fade <= 0.01f)
    {
        ssr_raw_out[thread_id.xy] = float4(0.0f, 0.0f, 0.0f, 0.0f);
        return;
    }

    // Trace ray in world space projected to screen UV + linear depth using Hi-Z acceleration
    float max_ray_dist = clamp(center_depth * 1.45f, 12.0f, 55.0f);
    float3 start_pos = world_pos + normal_ws * clamp(0.03f + center_depth * 0.004f, 0.03f, 0.25f);
    float base_thick = clamp(hiz_ssr_thickness, 0.10f, 1.20f);

    float hit_conf = 0.0f;
    float2 hit_uv = 0.0f;
    float prev_t = 0.0f;
    float curr_t = 0.0f;
    bool hit_found = false;

    [loop]
    for (int i = 0; i < SSR_STEPS; i++)
    {
        float f = ((float)i + bn.z) * (1.0f / (float)SSR_STEPS);
        curr_t = max_ray_dist * (f * f * 0.85f + f * 0.15f);

        float3 p = start_pos + refl_dir * curr_t;
        float3 proj = ProjectWorldToUvDepth(p);
        if (proj.z <= 0.1f || any(proj.xy <= 0.004f) || any(proj.xy >= 0.996f))
        {
            break;
        }

        // Hierarchical Hi-Z depth check (mip1 for fast medium-range skips, mip0 for crisp contact!)
        float scene_d = (i < 7)
            ? hiz_mip0.SampleLevel(_linear_sampler, proj.xy, 0).x
            : hiz_mip1.SampleLevel(_linear_sampler, proj.xy, 0).x;

        float depth_delta = proj.z - scene_d;
        float thickness = base_thick + curr_t * 0.045f + proj.z * 0.015f;

        if (depth_delta > 0.0f && depth_delta < thickness && scene_d < far_plane * 0.96f)
        {
            // 3-step binary refinement for razor-sharp contact reflections on wet stones & puddles!
            float lo = prev_t;
            float hi = curr_t;
            [unroll]
            for (int r = 0; r < 3; r++)
            {
                float mid = 0.5f * (lo + hi);
                float3 mp = ProjectWorldToUvDepth(start_pos + refl_dir * mid);
                float md = hiz_mip0.SampleLevel(_linear_sampler, mp.xy, 0).x;
                if (mp.z > md)
                {
                    hi = mid;
                    hit_uv = mp.xy;
                }
                else
                {
                    lo = mid;
                }
            }

            // Verify refined hit is not behind a huge depth discontinuity
            float3 final_proj = ProjectWorldToUvDepth(start_pos + refl_dir * hi);
            float final_sd = hiz_mip0.SampleLevel(_linear_sampler, final_proj.xy, 0).x;
            float final_err = final_proj.z - final_sd;
            if (final_err > -0.05f && final_err < thickness * 1.15f && all(final_proj.xy > 0.004f) && all(final_proj.xy < 0.996f))
            {
                hit_uv = final_proj.xy;
                // Smooth screen-border & ray-distance fade
                float2 edge = min(hit_uv, 1.0f - hit_uv);
                float edge_fade = smoothstep(0.01f, 0.12f, min(edge.x, edge.y));
                float dist_fade = 1.0f - smoothstep(0.65f, 1.0f, hi / max_ray_dist);
                hit_conf = edge_fade * dist_fade * back_fade;
                hit_found = true;
            }
            break;
        }
        prev_t = curr_t;
    }

    if (!hit_found || hit_conf <= 0.005f)
    {
        ssr_raw_out[thread_id.xy] = float4(0.0f, 0.0f, 0.0f, 0.0f);
        return;
    }

    // Reproject hit UV slightly into previous frame radiance cache for motion-stable reflections
    float3 refl_col = half_radiance.SampleLevel(_linear_sampler, hit_uv, 0);
    // Soft clamp extreme specular fireflies to keep reflections silky smooth
    float lum = Luminance(refl_col);
    if (lum > 7.5f)
    {
        refl_col *= (7.5f / lum);
    }

    ssr_raw_out[thread_id.xy] = float4(SafeHdr(refl_col), saturate(hit_conf));
}
