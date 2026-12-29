#include "GameData.hlsli"
#include "CustomData.hlsli"
#include "GBuffer.hlsli"
#include "Common.hlsli"
#include "Noise.hlsli"
#include "ShadowCommon.hlsli"

// Clean, Properly-Layered Quarter-Res Volumetric Sun-Shafts & Tree God-Rays
// Includes terrain height-map shadow occlusion, sky exterior_scale fix, cascade-scaled bias,
// and proper Beer-Lambert transmittance so shadows never bleed harshly behind fog layers!
RWTexture2D<float4> volfog_raw_out : register(u0);

#define VOLFOG_STEPS 12
#define VOLFOG_START_DIST 4.5f
#define VOLFOG_MAX_DIST 125.0f

float SampleCascadeShadowFast(float3 world_pos)
{
    // Terrain height-map shadow check first so mountains & hills properly block god-rays!
    TerrainShadowArgs terrain_args;
    terrain_args.shadow_height_map = _terrain_shadow_height_map;
    terrain_args.shadow_sampler = _point_sampler;
    terrain_args.world_position = world_pos;
    terrain_args.is_on_terrain = false;
    terrain_args.bias_offset_scale = float2(0.0f, 0.0f);
    float terrain_lit = ComputeTerrainShadow(terrain_args);
    if (terrain_lit <= 0.02f)
    {
        return 0.0f;
    }

    float3 shadow_pos = mul(float4(world_pos, 1.0f), directional_shadow_matrix).xyz;
    if (abs(shadow_pos.z) >= 0.999f)
    {
        return terrain_lit;
    }

    float4 dx = shadow_pos.x - cb13_8.xyzw;
    float4 dy = shadow_pos.y - cb13_9.xyzw;
    float4 m = max(abs(dx), abs(dy));
    float4 in_cascade = (m < cb13_10.xyzw) ? 1.0f : 0.0f;
    float4 valid_c = (float4(0.5f, 1.5f, 2.5f, 3.5f) < cascade_count) ? 1.0f : 0.0f;
    float count_in = dot(in_cascade, valid_c);
    if (count_in < 0.5f)
    {
        return terrain_lit;
    }

    uint c_idx = (uint)clamp((int)(cascade_count - count_in), 0, max(0, (int)cascade_count - 1));
    float2 uv_scale = cascade_shadow_params[c_idx].tex_coord_scale * float2(1.0f, -1.0f);
    float2 shadow_uv = shadow_pos.xy * uv_scale + cascade_shadow_params[c_idx].tex_coord_offset;
    if (any(shadow_uv < 0.001f) || any(shadow_uv > 0.999f))
    {
        return terrain_lit;
    }

    // Smooth 4-tap rotated diamond PCF filter eliminates blocky shadow cutoff stripes inside sunbeams
    float bias = 0.0018f + (float)c_idx * 0.0012f;
    float pcf_off = 0.00085f + 0.00045f * (float)c_idx;
    float2 offs[4] = {
        float2( pcf_off,  pcf_off * 0.35f),
        float2(-pcf_off, -pcf_off * 0.35f),
        float2(-pcf_off * 0.35f,  pcf_off),
        float2( pcf_off * 0.35f, -pcf_off)
    };
    float cascade_lit = 0.0f;
    [unroll]
    for (int t = 0; t < 4; t++)
    {
        float2 suv = clamp(shadow_uv + offs[t], 0.001f, 0.999f);
        float sm_depth = _cascade_shadow_map.SampleLevel(_point_sampler, float3(suv, c_idx), 0);
        cascade_lit += smoothstep(-bias * 1.5f, bias * 0.5f, sm_depth - shadow_pos.z);
    }
    return terrain_lit * (cascade_lit * 0.25f);
}

float DualHenyeyGreenstein(float cos_theta, float g)
{
    float g1 = clamp(g, 0.25f, 0.88f);
    float g2 = g1 * 0.35f;
    float p1 = (1.0f - g1 * g1) / (4.0f * PI * pow(max(1.0f + g1 * g1 - 2.0f * g1 * cos_theta, 0.004f), 1.5f));
    float p2 = (1.0f - g2 * g2) / (4.0f * PI * pow(max(1.0f + g2 * g2 - 2.0f * g2 * cos_theta, 0.004f), 1.5f));
    return min(p1 * 0.72f + p2 * 0.28f, 1.65f);
}

float FastVolumetricWisp(float3 p, float t)
{
    float3 q = p * 0.11f + float3(t * 0.06f, t * 0.03f, -t * 0.015f);
    float w1 = sin(q.x + cos(q.y * 0.73f + q.z * 0.51f));
    float w2 = cos(q.y * 1.31f - sin(q.x * 0.67f - q.z * 0.89f));
    return 0.82f + 0.18f * (w1 * w2);
}

[numthreads(8, 8, 1)]
void CSMain(uint3 thread_id : SV_DispatchThreadID)
{
    uint qtr_w = max(1u, (uint)screenDimensions.x >> 2);
    uint qtr_h = max(1u, (uint)screenDimensions.y >> 2);
    if (thread_id.x >= qtr_w || thread_id.y >= qtr_h)
    {
        return;
    }

    int2 full_coord = min(int2(thread_id.xy) * 4 + int2(1, 1), int2(screenDimensions.xy) - 1);
    float dev_depth = _g_buffer_depth.Load(int3(full_coord, 0));
    float inv_d = dev_depth * cameraDepthRange.x + cameraDepthRange.y;
    bool is_sky = (inv_d >= 0.9999f);
    float scene_depth = is_sky ? VOLFOG_MAX_DIST : DeviceToSceneDepth(dev_depth);
    // CRITICAL FIX: unwritten sky pixels in _ao_shadow_interior_mask hold 0.0, which previously cut sky god-rays by 75%!
    float exterior_scale = is_sky ? 1.0f : saturate(_ao_shadow_interior_mask.Load(int3(full_coord, 0)).z);

    float2 uv = ThreadIdToTexCoord(thread_id.xy, float2(1.0f / (float)qtr_w, 1.0f / (float)qtr_h));
    float3 world_far = NdcToWorldPosition(float3(uv * float2(2.0f, -2.0f) + float2(-1.0f, 1.0f), max(dev_depth, 1e-5f)));
    float3 cam_pos = cameraPosition.xyz;
    float3 ray_vec = world_far - cam_pos;
    float ray_len = length(ray_vec);
    float3 ray_dir = ray_vec / max(ray_len, 1e-4f);

    float max_march_dist = is_sky ? VOLFOG_MAX_DIST : min(min(scene_depth, ray_len), VOLFOG_MAX_DIST);
    if (max_march_dist <= VOLFOG_START_DIST || volumetric_fog_intensity <= 0.001f)
    {
        volfog_raw_out[thread_id.xy] = float4(0.0f, 0.0f, 0.0f, 1.0f);
        return;
    }

    // 100% Lighting-Mod .env Color Palette (no raw unscaled HDR green/yellow washout!)
    float3 sun_dir = normalize(directional_light_direction.xyz);
    float cos_theta = dot(ray_dir, sun_dir);
    float mie_phase = DualHenyeyGreenstein(cos_theta, volumetric_fog_anisotropy);
    float sun_elev = saturate(sun_dir.z * 5.0f - 0.05f);

    // Pull exact atmospheric shaft color from the lighting mod's .env (fogColorFront + sunColorHorizon)
    float3 env_fog_col = lerp(fogColorMiddle.rgb, fogColorFront.rgb, saturate(cos_theta * 0.5f + 0.5f));
    float3 env_sun_tint = max(sunColorHorizon.rgb, env_fog_col);
    float3 shaft_col = lerp(env_fog_col, env_sun_tint, 0.35f);
    // Normalize luminance cleanly so bright lighting mods never turn cliffs into milky soup!
    float shaft_luma = Luminance(shaft_col);
    if (shaft_luma > 0.75f)
    {
        shaft_col *= (0.75f / shaft_luma);
    }

    // Directional sunbeams ONLY (FogPS owns ambient haze 100% -> zero dark shadow curtains painted over fog!)
    float3 sun_contrib_base = shaft_col * (mie_phase * 0.66f * sun_elev);
    float3 amb_contrib_base = float3(0.0f, 0.0f, 0.0f);

    float jitter = GetAnimatedBlueNoiseRepeat(int2(thread_id.xy), 32).x;

    // Physical atmospheric shaft density & Beer-Lambert attenuation (obscures background shadows naturally behind rays!)
    float base_density = 0.0040f * volumetric_fog_intensity * lerp(0.25f, 1.0f, exterior_scale);
    float height_k = clamp(volumetric_fog_height_falloff, 0.005f, 0.25f);
    float ref_height = cam_pos.z - 1.5f;

    uint num_local_lights = (volumetric_fog_local_lights > 0.01f) ? min(asuint(unknown01[4].x), 6u) : 0u;

    float3 inscatter = 0.0f;
    float transmittance = 1.0f;

    [loop]
    for (int i = 0; i < VOLFOG_STEPS; i++)
    {
        float f0 = (float)i * (1.0f / (float)VOLFOG_STEPS);
        float f1 = (float)(i + 1) * (1.0f / (float)VOLFOG_STEPS);
        float t_start = lerp(VOLFOG_START_DIST, max_march_dist, f0 * f0);
        float t_end = lerp(VOLFOG_START_DIST, max_march_dist, f1 * f1);
        float dt = max(t_end - t_start, 0.01f);
        float t_sample = lerp(t_start, t_end, jitter);

        float3 sample_pos = cam_pos + ray_dir * t_sample;
        float near_ramp = smoothstep(VOLFOG_START_DIST, 16.0f, t_sample);
        float h_above = max(sample_pos.z - ref_height, 0.0f);
        float height_density = exp(-h_above * height_k);
        float wisp = FastVolumetricWisp(sample_pos, game_time);
        float step_density = base_density * height_density * wisp * near_ramp;

        float sun_lit = (sun_elev > 0.005f) ? SampleCascadeShadowFast(sample_pos) : 0.0f;
        float3 step_light = sun_contrib_base * sun_lit + amb_contrib_base;

        // Subtle localized volumetric halos around real torches & campfires (especially moody at night/caves)
        if (num_local_lights > 0u && t_sample < 28.0f)
        {
            [loop]
            for (uint li = 0u; li < num_local_lights; li++)
            {
                if (local_lights[li].flags == -2147477504)
                {
                    continue;
                }
                float3 l_vec = local_lights[li].position - sample_pos;
                float l_dist_sq = dot(l_vec, l_vec);
                float l_rad = max(local_lights[li].radius, 0.5f);
                if (l_dist_sq < l_rad * l_rad)
                {
                    float atten = saturate(1.0f - sqrt(l_dist_sq) / l_rad);
                    atten = (atten * atten) / (1.0f + l_dist_sq * 0.45f);
                    step_light += local_lights[li].color * (atten * volumetric_fog_local_lights * 0.25f);
                }
            }
        }

        float step_trans = exp(-step_density * dt);
        inscatter += transmittance * step_light * (1.0f - step_trans);
        transmittance *= step_trans;
    }

    // Smooth shoulder cap on additive inscatter so bright shafts look silky & natural without clipping
    float ins_luma = Luminance(inscatter);
    if (ins_luma > 0.001f)
    {
        float max_ins = 0.62f;
        float soft_luma = max_ins * (ins_luma / (ins_luma + max_ins * 0.85f));
        inscatter *= (soft_luma / ins_luma);
    }

    // Shadowed air keeps transmittance = 1.0 (zero dark bands over FogPS haze!);
    // bright sunlit/torch god-rays gently veil shadowed geometry behind them.
    float out_trans = clamp(1.0f / (1.0f + Luminance(inscatter) * 0.42f), 0.78f, 1.0f);
    volfog_raw_out[thread_id.xy] = float4(SafeHdr(inscatter), out_trans);
}
