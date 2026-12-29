#include "CustomData.hlsli"
#include "WaterCommon.hlsli"
#include "GBuffer.hlsli"
#include "Noise.hlsli"
#include "RainWetnessCommon.hlsli"

Texture2D<float4> ao_shadow_interior_texture : register(t16);
Texture2D<float4> t7 : register(t7);
Texture2D<float4> t6 : register(t6);
Texture2D<float4> specular_mask_texture : register(t4);
Texture2D<uint2> stencil_texture : register(t3);
Texture2D<float4> normal_roughness_texture : register(t2);
Texture2D<float4> albedo_translucency_texture : register(t1);
Texture2D<float> depth_texture : register(t0);

SamplerState s6_s : register(s6);

cbuffer cb13 : register(b13)
{
float4 cb13[57];
}

cbuffer cb12 : register(b12)
{
float4 cb12[219];
}

#define cmp -

RWTexture2D<float4> output : register(u0);


float3 FresnelSchlick(float cosTheta, float3 F0, float3 F90)
{
    return F0 + (F90 - F0) * pow(clamp(1.0 - cosTheta, 0.0, 1.0), 5.0);
}


float _DistributionGGX(float3 N, float3 H, float roughness)
{
    float a = roughness * roughness;
    float a2 = a * a;
    float NdotH = max(dot(N, H), 0.0);
    float NdotH2 = NdotH * NdotH;

    float num = a2;
    float denom = (NdotH2 * (a2 - 1.0) + 1.0);
    denom = PI * denom * denom;

    return num / denom;
}

float _GeometrySchlickGGX(float NdotV, float roughness)
{
    // roughness remapping from Ryse: Son of Rome
    float r = (roughness * 0.5 + 0.8);
    float k = (r * r) / 2.0;

    float num = NdotV;
    float denom = NdotV * (1.0 - k) + k;

    return num / denom;
}
float _GeometrySmith(float3 N, float3 V, float3 L, float roughness)
{
   // roughness = roughness * 0.5 + 0.8;
    float NdotV = max(dot(N, V), 0.00001);
    float NdotL = max(dot(N, L), 0.0);
    float ggx2 = _GeometrySchlickGGX(NdotV, roughness);
    float ggx1 = _GeometrySchlickGGX(NdotL, roughness);

    return ggx1 * ggx2;
}

float Fr_DisneyDiffuse(float NdotV, float NdotL, float LdotH, float linearRoughness)
{
    float energyBias = lerp(0, 0.5, linearRoughness);
    float energyFactor = lerp(1.0, 1.0 / 1.51, linearRoughness);
    float fd90 = energyBias + 2.0 * LdotH * LdotH * linearRoughness;
    float3 f0 = float3(1.0f, 1.0f, 1.0f);
    float lightScatter = FresnelSchlick(NdotL, f0, fd90).r;
    float viewScatter = FresnelSchlick(NdotV, f0, fd90).r;
    return lightScatter * viewScatter * energyFactor;
}

float3 OrenNayarDiffuse(float l_dot_v, float n_dot_l, float n_dot_v, float roughness, float3 albedo)
{
    float s = l_dot_v - n_dot_l * n_dot_v;
    float t = lerp(1.0, max(n_dot_l, n_dot_v), step(0.0, s));

    float sigma2 = roughness * roughness;
    float3 A = 1.0 + sigma2 * (albedo / (sigma2 + 0.13) + 0.5 / (sigma2 + 0.33));
    float B = 0.45 * sigma2 / (sigma2 + 0.09);

    return albedo * (A + B * s / t) * PI_RCP;
}

// Emmanuel Turquin (2019) Multi-Scattering GGX Energy Compensation:
// Restores physical energy lost by single-scatter GGX on rough metals, chainmail, swords, stone & leather!
float3 ComputeMultiScatterEnergyComp(float n_dot_v, float roughness, float3 F0)
{
    if (!enable_multiscatter_ggx)
    {
        return float3(1.0f, 1.0f, 1.0f);
    }
    // Fast analytical fit to directional GGX albedo E(mu, alpha)
    float r = saturate(roughness);
    float a = r * r;
    float e_ss = 1.0f - (0.34f * a + 0.46f * r * pow(1.0f - saturate(n_dot_v), 2.2f)) * saturate(r * 1.25f);
    e_ss = clamp(e_ss, 0.28f, 1.0f);
    float comp = (1.0f - e_ss) / e_ss;
    return 1.0f + F0 * (comp * 1.15f);
}

// Jimenez / Frostbite Aperture Micro-Shadowing (cobblestone cracks, grass blades, chainmail, bark grooves)
float ComputeMicroShadow(float ao, float n_dot_l)
{
    if (!enable_micro_shadowing || micro_shadow_strength <= 0.001f)
    {
        return 1.0f;
    }
    float aperture = 2.0f * ao * ao - 1.0f;
    float micro = saturate(abs(n_dot_l) + aperture);
    return lerp(1.0f, micro, saturate(micro_shadow_strength * 0.85f));
}

// Procedural World-Space Ice Crystal Snow Glints (Skellige sunlight & torchlight diamond sparkles!)
float ComputeSnowGlint(float3 world_pos, float3 normal_ws, float3 view_dir, float3 light_dir, float3 albedo_srgb, float roughness, float cam_dist)
{
    if (!enable_snow_glints || snow_glint_strength <= 0.005f || cam_dist > 34.0f)
    {
        return 0.0f;
    }
    // Detect cold bright snow surfaces (high luminance, low warm saturation, upward-facing, rough matte snow)
    float lum = Luminance(albedo_srgb);
    float max_c = max(albedo_srgb.r, max(albedo_srgb.g, albedo_srgb.b));
    float min_c = min(albedo_srgb.r, min(albedo_srgb.g, albedo_srgb.b));
    float chroma = max_c - min_c;
    float is_snow = smoothstep(0.56f, 0.78f, lum)
                  * (1.0f - smoothstep(0.08f, 0.20f, chroma))
                  * smoothstep(0.45f, 0.82f, normal_ws.z)
                  * smoothstep(0.40f, 0.72f, roughness);
    if (is_snow <= 0.01f)
    {
        return 0.0f;
    }

    float dist_fade = 1.0f - smoothstep(14.0f, 34.0f, cam_dist);
    // Micro-facet world-space grid (~2.5cm ice grains) with random crystal facet orientation
    float3 cell = floor(world_pos * 38.0f + view_dir * 0.25f);
    float3 rnd = frac(sin(float3(
        dot(cell, float3(127.1f, 311.7f, 74.7f)),
        dot(cell, float3(269.5f, 183.3f, 246.1f)),
        dot(cell, float3(113.5f, 271.9f, 124.6f)))) * 43758.5453f);

    float3 facet_n = normalize(normal_ws + (rnd - 0.5f) * 1.15f);
    float3 h_vec = normalize(light_dir + view_dir);
    float sparkle = pow(saturate(dot(facet_n, h_vec)), 96.0f);
    float sparse = step(0.92f, rnd.x);
    return sparkle * sparse * is_snow * dist_fade * snow_glint_strength;
}

// Lagarde / Frostbite Specular Occlusion from NdotV, AO, and roughness
float ComputeSpecularOcclusion(float n_dot_v, float ao, float roughness)
{
    return saturate(pow(max(n_dot_v + ao, 1e-4f), exp2(-16.0f * roughness - 1.0f)) - 1.0f + ao);
}

// Fast 4-direction dual-radius blue-noise screen-space horizon bent normal & crevice occlusion (2x faster!)
void ComputeScreenSpaceBentNormal(uint2 pixel_coord, float center_device_depth, float3 world_pos, float3 normal, out float3 bent_normal, out float horizon_ao)
{
    float center_scene_depth = DeviceToSceneDepth(center_device_depth);
    // Distant surfaces (>40m) have sub-pixel crevices -> skip 4 depth fetches & world reconstructions!
    if (center_scene_depth > 40.0f)
    {
        bent_normal = normal;
        horizon_ao = 1.0f;
        return;
    }
    float dist_fade = 1.0f - smoothstep(26.0f, 40.0f, center_scene_depth);
    float2 noise = GetAnimatedBlueNoise(int2(pixel_coord)).xy;
    float angle_offset = noise.x * PI_2;

    float3 unoccluded_dir = normal * 1.6f;
    float occluded_sum = 0.0f;
    const int num_dirs = 4;
    const float base_radius_px = clamp(26.0f / max(center_scene_depth * 0.35f, 1.0f), 3.0f, 18.0f);

    [unroll]
    for (int i = 0; i < num_dirs; i++)
    {
        float theta = angle_offset + (float)i * (PI_2 / (float)num_dirs);
        float sn, cs;
        sincos(theta, sn, cs);
        float2 dir2d = float2(cs, sn);
        float radius_mult = ((i & 1) == 0) ? lerp(0.42f, 0.68f, noise.y) : lerp(0.78f, 1.05f, frac(noise.y + 0.5f));
        float radius_px = base_radius_px * radius_mult;

        int2 sample_coord = clamp(int2(pixel_coord) + int2(round(dir2d * radius_px)), int2(0, 0), int2(screenDimensions.xy) - 1);
        float sample_dev_depth = depth_texture.Load(int3(sample_coord, 0));
        float3 sample_world = PixelToWorldPosition(sample_coord, sample_dev_depth);

        float3 delta = sample_world - world_pos;
        float dist_sq = dot(delta, delta);
        if (dist_sq > 1e-5f && dist_sq < 6.25f)
        {
            float inv_dist = rsqrt(dist_sq);
            float3 sample_dir = delta * inv_dist;
            float horizon_cos = dot(sample_dir, normal);
            float dist_falloff = saturate(1.0f - (dist_sq * inv_dist) * 0.38f);
            float occ = saturate(horizon_cos - 0.06f) * dist_falloff;
            occluded_sum += occ;
            unoccluded_dir -= sample_dir * (occ * 0.90f);
        }
        else
        {
            unoccluded_dir += normal * 0.16f;
        }
    }

    horizon_ao = lerp(1.0f, saturate(1.0f - (occluded_sum * 0.25f) * 1.25f), dist_fade);
    float3 raw_bent = normalize(unoccluded_dir);
    bent_normal = normalize(lerp(normal, raw_bent, saturate(bent_normal_strength) * dist_fade));
}

// Stage 1: Upgraded 3-octave domain-warped drifting cumulus cloud shadows
float ComputeCloudShadowFactor(float3 world_pos, float3 sun_dir, float exterior_scale)
{
    float sun_elev = saturate(sun_dir.z * 4.5f - 0.10f);
    float mask = exterior_scale * sun_elev;
    if (mask <= 0.001f || cloud_shadow_intensity <= 0.001f)
    {
        return 1.0f;
    }

    float2 projected_xy = world_pos.xy - (sun_dir.xy / max(sun_dir.z, 0.24f)) * (world_pos.z * 0.35f);
    float2 base_uv = projected_xy * (0.0024f * max(cloud_shadow_scale, 0.1f));
    float t = game_time * 0.028f * cloud_shadow_speed;

    // Gentle domain warp for natural billowing cumulus breaks instead of uniform blobs
    float2 drift_main = float2(1.0f, 0.38f) * t;
    float2 drift_detail = float2(0.72f, 0.65f) * (t * 1.25f);
    float warp = SimplexNoise2D(base_uv * 0.75f + drift_detail * 0.45f) * 0.35f;

    float2 cloud_uv = base_uv + drift_main + float2(warp, -warp * 0.7f);
    float n0 = SimplexNoise2D(cloud_uv) * 0.5f + 0.5f;
    float n1 = SimplexNoise2D(cloud_uv * 2.15f + drift_detail * 0.25f) * 0.5f + 0.5f;
    float n2 = SimplexNoise2D(cloud_uv * 4.4f - drift_main * 0.3f) * 0.5f + 0.5f;
    float fbm = n0 * 0.58f + n1 * 0.29f + n2 * 0.13f;

    // Feathered cumulus penumbra
    float cloud_cover = smoothstep(0.47f, 0.76f, fbm);

    float cam_dist = length(world_pos.xy - cb12[0].xy);
    float dist_fade = 1.0f - smoothstep(280.0f, 700.0f, cam_dist);

    return 1.0f - cloud_cover * saturate(cloud_shadow_intensity) * mask * dist_fade;
}


[numthreads(16, 16, 1)]
void CSMain(uint3 thread_id : SV_DispatchThreadID)
{
    float4 r0, r1, r2, r3, r4, r5, r6, r7, r8, r9, r10, r11, r12, r13, r14, r15, r16, r17, r18, r19;

    r0.xy = thread_id.xy;
    r0.zw = float2(0, 0);
    r1.x = depth_texture.Load(r0.xyw).x;
    r1.y = r1.x * cb12[22].x + cb12[22].y;
    r1.y = cmp(r1.y < 1);

    float3 direct = 0;

    // used to simulate wetness
    float albedo_scale = 1;
    float rain_albedo_darken = 1.0f;
    float water_depth = _water_depth.Load(int3(thread_id.xy, 0));

    [branch]
    if (r1.y != 0)
    {
        r1.y = albedo_translucency_texture.Load(r0.xyw).w;
        r2.xyzw = normal_roughness_texture.Load(r0.xyw).xyzw;

        float roughness = r2.w;

        r2.xyz = float3(-0.5, -0.5, -0.5) + r2.xyz;
        r1.z = dot(r2.xyz, r2.xyz);
        r1.z = rsqrt(r1.z);
        r3.xyz = r2.xyz * r1.zzz;
        float3 normal = r3.xyz;
        r2.xy = (uint2)r0.xy;
        r4.xyzw = cb12[211].xyzw * r2.yyyy;
        r4.xyzw = cb12[210].xyzw * r2.xxxx + r4.xyzw;
        r4.xyzw = cb12[212].xyzw * r1.xxxx + r4.xyzw;
        r4.xyzw = cb12[213].xyzw + r4.xyzw;
        r4.xyz = r4.xyz / r4.www;

        float3 world_position = r4.xyz;
        float center_device_depth = r1.x;

        r5.xyz = cb12[0].xyz + -r4.xyz;
        r1.x = dot(r5.xyz, r5.xyz);
        r1.x = rsqrt(r1.x);
        r6.xyz = r5.xyz * r1.xxx;
        float3 v = r6.xyz;
        r7.xyzw = ao_shadow_interior_texture.Load(r0.xyw).xyzw;
        float shadow_factor = r7.y;

        float exterior_lighting_scale = r7.z;

        // Stage 1: Cloud Shadows projected softly onto exterior surfaces (skip at night or indoors!)
        float cloud_shadow = 1.0f;
        [branch]
        if (enable_cloud_shadows && exterior_lighting_scale > 0.01f && cb13[0].z > 0.025f)
        {
            cloud_shadow = ComputeCloudShadowFactor(world_position, cb13[0].xyz, exterior_lighting_scale);
            shadow_factor *= cloud_shadow;
            r7.y = shadow_factor;
        }

        r8.xyzw = specular_mask_texture.Load(r0.xyw).xyzw;
        r8.xyz = log2(r8.xyz);
        r8.xyz = float3(2.20000005, 2.20000005, 2.20000005) * r8.xyz;
        r8.xyz = exp2(r8.xyz);

        float3 F0 = r8.xyz;

        float3 specular_color = r8.xyz;

        // emulate wetness with reduced albedo (https://seblagarde.wordpress.com/2013/04/14/water-drop-3b-physically-based-wet-surfaces/)
        float porosity = saturate((roughness - 0.5) / 0.4);
        float metalness = saturate((dot(specular_color, 0.33) * 1000 - 500));
        albedo_scale = lerp(1, 0.2, (1 - metalness) * porosity);

        r1.w = r8.w * 255 + 0.5;
        r1.w = (uint)r1.w;

        uint stencil_mask = stencil_texture.Load(int3(thread_id.xy, 0)).y;
        uint mask = r1.w;
        if (stencil_mask != STENCIL_BIT_VEGETATION)
        {
              F0 = max(0.02, F0);
        }

        // Stage 2: Material-Aware E3 Glossy Ground, Mud & Grass (subtle & grounded, never overbrightens sunlit earth!)
        bool is_e3_ground_or_grass = ((stencil_mask & STENCIL_BIT_TERRAIN) != 0) || (mask == G_BUFFER_OBJECT_MASK_GRASS);
        bool is_e3_grass = (mask == G_BUFFER_OBJECT_MASK_GRASS);
        float e3_grazing_boost_factor = 0.0f;
        float3 e3_ground_albedo_srgb = float3(0.5f, 0.5f, 0.5f);
        if (enable_e3_glossy_ground && is_e3_ground_or_grass)
        {
            e3_ground_albedo_srgb = albedo_translucency_texture.Load(r0.xyw).xyz;
            // Dark damp mud/soil/cobbles get gently glossier than dry bright sand/dirt
            float damp_affinity = is_e3_grass ? 0.30f : lerp(0.70f, 0.22f, smoothstep(0.10f, 0.42f, Luminance(e3_ground_albedo_srgb)));
            float eff_rough_scale = lerp(1.0f, e3_ground_roughness_scale, saturate(damp_affinity));
            roughness = clamp(roughness * eff_rough_scale, is_e3_grass ? 0.52f : 0.40f, 0.96f);
            r2.w = roughness;

            float n_dot_v_e3 = saturate(dot(normal, v));
            e3_grazing_boost_factor = pow(1.0f - n_dot_v_e3, 3.6f) * e3_ground_fresnel_boost * saturate(damp_affinity);
            F0 = max(F0, float3(0.028f, 0.028f, 0.028f) * (1.0f + 0.22f * e3_grazing_boost_factor));
            r8.xyz = max(r8.xyz, F0);
        }

        // Dynamic Rain Wetness + Procedural Puddle Ripples (activates automatically in rain OR via F8 override)
        float rain_puddle_factor = 0.0f;
        [branch]
        if (enable_rain_wetness && dynamic_rain_wetness > 0.005f && exterior_lighting_scale > 0.25f
            && ((stencil_mask & (STENCIL_BIT_CHARACTER | STENCIL_BIT_CHARACTER_HAIR_SKIN | STENCIL_BIT_VEGETATION)) == 0))
        {
            float ext_wet_mask = smoothstep(0.25f, 0.70f, exterior_lighting_scale);
            float wet_up = smoothstep(0.35f, 0.85f, normal.z);
            float wet_amt = saturate(dynamic_rain_wetness * rain_wetness_strength) * ext_wet_mask * wet_up;

            // Lagarde physically-based porous albedo darkening (wet stone/mud/wood darkens richly; metals stay crisp)
            rain_albedo_darken = lerp(1.0f, lerp(1.0f, 0.44f, (1.0f - metalness) * saturate(porosity * 0.85f + 0.25f)), wet_amt);
            roughness = lerp(roughness, clamp(roughness * 0.40f, 0.10f, 0.65f), wet_amt);

            // Organic puddle pockets with flattened mirror surface & animated concentric raindrop ripple rings!
            rain_puddle_factor = ComputeRainPuddleMask(world_position, normal, exterior_lighting_scale, dynamic_rain_wetness);
            if (rain_puddle_factor > 0.01f)
            {
                float cam_d_rain = length(world_position - cb12[0].xyz);
                float2 rip = ComputeRainPuddleRippleOffset(world_position, cam_d_rain);
                float3 puddle_n = normalize(float3(rip.x, rip.y, 1.0f));
                normal = normalize(lerp(normal, puddle_n, rain_puddle_factor));
                r3.xyz = normal;
                roughness = lerp(roughness, 0.045f, rain_puddle_factor);
                F0 = lerp(F0, max(F0, float3(0.032f, 0.032f, 0.032f)), rain_puddle_factor);
                r8.xyz = max(r8.xyz, F0);
                rain_albedo_darken *= lerp(1.0f, 0.68f, rain_puddle_factor);
            }
            r2.w = roughness;
        }

        // Triplanar Rain Streaks trickling down static vertical stone walls & wood during real rain (never on characters!)
        if (enable_rain_wetness && enable_rain_streaks && dynamic_rain_wetness > 0.01f && exterior_lighting_scale > 0.25f
            && ((stencil_mask & (STENCIL_BIT_CHARACTER | STENCIL_BIT_CHARACTER_HAIR_SKIN | STENCIL_BIT_VEGETATION)) == 0))
        {
            float cam_d_st = length(world_position - cb12[0].xyz);
            float streak = ComputeTriplanarRainStreaks(world_position, normal, exterior_lighting_scale, dynamic_rain_wetness, cam_d_st);
            if (streak > 0.01f)
            {
                roughness = lerp(roughness, 0.08f, streak * 0.85f);
                F0 = max(F0, float3(0.036f, 0.036f, 0.036f) * streak);
                r8.xyz = max(r8.xyz, F0);
                rain_albedo_darken *= lerp(1.0f, 0.72f, streak * (1.0f - metalness));
                r2.w = roughness;
            }
        }

        // Bent Normals + Specular Occlusion preparation
        float3 bent_normal = normal;
        float horizon_ao = 1.0f;
        [branch]
        if (enable_bent_normals_so)
        {
            ComputeScreenSpaceBentNormal(thread_id.xy, center_device_depth, world_position, normal, bent_normal, horizon_ao);
        }

        r2.x = (int)r1.w & 11;
        r2.x = r2.x ? 0 : 1;
        r2.y = cmp(0 < r7.y);
        if (r2.y != 0)
        {
            r1.w = (int)r1.w & 8;
            r9.xy = r1.ww ? cb13[3].xy : float2(1, 0);
            r1.w = dot(cb13[0].xyz, r3.xyz);
            r2.y = saturate(r1.w);
            r3.w = r2.y + r9.y;
            r3.w = r3.w + r1.y;
            r3.w = cmp(0 < r3.w);
            if (r3.w != 0)
            {
                r3.w = r1.w * r9.x + r9.y;
                r9.xyz = saturate(r3.www);
                r5.xyz = r5.xyz * r1.xxx + cb13[0].xyz;
                r1.x = dot(r5.xyz, r5.xyz);
                r1.x = rsqrt(r1.x);
                r5.xyz = r5.xyz * r1.xxx;
                r1.x = dot(r5.xyz, r6.xyz);
                r1.x = 1 + -abs(r1.x);
                r1.x = max(0, r1.x);
                r3.w = r1.x * r1.x;
                r3.w = r3.w * r3.w;
                r1.x = r3.w * r1.x;
                r3.w = 1 + -r2.w;
                r10.xyz = float3(1, 1, 1) + -r8.xyz;
                r11.xyz = max(float3(0, 0, 0), r10.xyz);
                r11.xyz = cb13[56].xxx * r11.xyz;
                r11.xyz = r11.xyz * r1.xxx;
                r1.x = 1 + cb13[56].z;
                r1.x = -cb13[56].z * r3.w + r1.x;
                r11.xyz = r11.xyz / r1.xxx;
                r11.xyz = r11.xyz + r8.xyz;
                r12.xyz = float3(1, 1, 1) + -r11.xyz;
                r12.xyz = r12.xyz * r9.zzz;
                r12.xyz = float3(0.318309873, 0.318309873, 0.318309873) * r12.xyz;
                r1.x = cmp(0 < r1.y);
                if (r1.x != 0)
                {
                    r1.x = 1 + r1.w;
                    r1.x = 0.5 * r1.x;
                    r3.w = dot(cb13[0].xyz, -r6.xyz);
                    r3.w = 1 + r3.w;
                    r3.w = 0.5 * r3.w;
                    r4.w = dot(r3.xyz, -r6.xyz);
                    r4.w = 1 + r4.w;
                    r4.w = cb12[36].w * r4.w;
                    r3.w = r3.w * r3.w;
                    r4.w = 0.5 * r4.w;
                    r3.w = r3.w * r3.w + -r1.x;
                    r1.x = cb12[36].x * r3.w + r1.x;
                    r1.x = r4.w * r1.x;
                    r3.w = cb12[36].y * r1.y;
                    r10.xyz = cb12[36].zzz * r10.xyz + -r12.xyz;
                    r10.xyz = r3.www * r10.xyz + r12.xyz;
                    r12.xyz = r1.xxx * r1.yyy + r10.xyz;
                }
                r10.xy = -cb12[0].xy + r4.xy;
                r1.x = dot(r10.xy, r10.xy);
                r1.x = sqrt(r1.x);
                r3.w = saturate(r4.z * cb12[218].z + cb12[218].w);
                r10.xyz = -cb13[52].xyz + cb13[51].xyz;
                r10.xyz = r3.www * r10.xyz + cb13[52].xyz;
                r1.x = saturate(r1.x * cb12[218].x + cb12[218].y);
                r10.xyz = -cb13[1].xyz + r10.xyz;
                r10.xyz = r1.xxx * r10.xyz + cb13[1].xyz;
                r12.xyz = r12.xyz * r7.yyy;
                r12.xyz = r12.xyz * r10.xyz;
                r1.x = cmp(0 < r1.w);
                if (r1.x != 0)
                {
                    r1.x = saturate(dot(r3.xyz, r5.xyz));
                    r1.w = dot(r3.xyz, r6.xyz);
                    r3.w = r2.w * r2.w;
                    r4.w = r3.w * r3.w;
                    r1.x = r1.x * r1.x;
                    r3.w = r3.w * r3.w + -1;
                    r1.x = r1.x * r3.w + 1;
                    r1.x = r1.x * r1.x;
                    r1.x = 3.14152002 * r1.x;
                    r1.x = r4.w / r1.x;
                    r3.w = 1 + r2.w;
                    r3.w = r3.w * r3.w;
                    r4.w = 0.125 * r3.w;
                    r3.w = -r3.w * 0.125 + 1;
                    r5.x = r2.y * r3.w + r4.w;
                    r5.x = r2.y / r5.x;
                    r3.w = abs(r1.w) * r3.w + r4.w;
                    r3.w = abs(r1.w) / r3.w;
                    r3.w = r5.x * r3.w;
                    r1.x = r3.w * r1.x;
                    r5.xyz = r1.xxx * r11.xyz;
                    r1.x = r2.y * abs(r1.w);
                    r1.x = 4 * r1.x;
                    r5.xyz = r5.xyz / r1.xxx;
                    r5.xyz = r5.xyz * r2.yyy;
                }
                else
                {
                    r5.xyz = float3(0, 0, 0);
                }
                r5.xyz = r7.yyy * r5.xyz;
                r5.xyz = r5.xyz * r10.xyz;
            }
            else
            {
                r9.xyz = float3(0, 0, 0);
                r12.xyz = float3(0, 0, 0);
                r5.xyz = float3(0, 0, 0);
            }
        }
        else
        {
            r9.xyz = float3(0, 0, 0);
            r12.xyz = float3(0, 0, 0);
            r5.xyz = float3(0, 0, 0);
        }


         [branch]
        if (enable_pbr_lighting) 
        {
            r5.xyz = 0;
            float3 l = cb13[0].xyz;
            float n_dot_l = dot(normal, l);
            float3 half_vector = normalize(l + v.xyz);
            float n_dot_v = max(0, dot(normal, v));
            float l_dot_h = max(0, dot(l, half_vector));
            float l_dot_v = dot(l, v);
            float3 F90 = min(1, F0 * 50);
            if (0 < dot(normal, l) && shadow_factor > 0 && n_dot_v >= 0)
            {
                float NDF = _DistributionGGX(normal, half_vector, roughness);
                float G = _GeometrySmith(normal, v, l.xyz, roughness);

                float3 F = FresnelSchlick(max(dot(half_vector, v), 0.0), F0, F90);

                float3 numerator = NDF * G * F;
                float denominator = 4.0 * max(dot(normal, v) * n_dot_l, 0.00001);
                r5.xyz = (numerator / denominator) * ComputeMultiScatterEnergyComp(n_dot_v, roughness, F0);
            }
            float3 specular_direct = r5.xyz;

            // tone down specular under water
            specular_direct *= 0.1 + 0.9 * smoothstep(0, -0.1, water_depth);

            float4 albedo_translucency = albedo_translucency_texture.Load(r0.xyz).xyzw;
            float3 albedo = pow(albedo_translucency.xyz, 2.2) * rain_albedo_darken;

            // Micro-Shadowing in cobblestone cracks & stone crevices (gentle on grass/foliage to preserve lush sunlit art direction!)
            bool is_veg_or_grass = ((stencil_mask & STENCIL_BIT_VEGETATION) != 0) || (mask == G_BUFFER_OBJECT_MASK_GRASS);
            float micro_sh = ComputeMicroShadow(saturate(r7.x), n_dot_l);
            if (is_veg_or_grass)
            {
                micro_sh = lerp(1.0f, micro_sh, 0.22f);
            }

            if (n_dot_l > 0)
            {
                float3 diffuse_direct = Fr_DisneyDiffuse(n_dot_v, n_dot_l, l_dot_h, Square(roughness));
                diffuse_direct = lerp(1, diffuse_direct, F90);
                diffuse_direct *= albedo * PI_RCP;

                // Procedural Skellige Snow Glints (diamond ice crystals twinkling in sunlight!)
                if (enable_snow_glints && shadow_factor > 0.05f)
                {
                    float cam_d_sn = length(world_position - cb12[0].xyz);
                    float glint = ComputeSnowGlint(world_position, normal, v, l, albedo_translucency.xyz, roughness, cam_d_sn);
                    specular_direct += float3(1.15f, 1.25f, 1.45f) * (glint * 2.8f);
                }

                // Stage 2: E3 Glossy Ground / Grass grazing highlight (subtle, natural, never overbrightens sunlit ground!)
                if (enable_e3_glossy_ground && is_e3_ground_or_grass)
                {
                    float sun_grazing = pow(saturate(dot(l, -v) * 0.5f + 0.5f), 2.8f);
                    float meadow_shimmer = is_e3_grass ? (0.035f * sun_grazing * e3_ground_fresnel_boost) : 0.0f;
                    float spec_boost = min(0.24f, e3_grazing_boost_factor * 0.20f + meadow_shimmer + e3_ground_bloom_boost * 0.12f * saturate(1.0f - roughness));
                    specular_direct *= (1.0f + spec_boost);
                }

                // Stage 2: Very Subtle Satin Coat Sheen (restrained so cloth/leather characters NEVER look oily or wet!)
                if (enable_roach_satin_coat && ((stencil_mask & STENCIL_BIT_CHARACTER) != 0) && ((stencil_mask & STENCIL_BIT_CHARACTER_HAIR_SKIN) == 0))
                {
                    float coat_mask = (1.0f - metalness) * smoothstep(0.32f, 0.48f, roughness) * (1.0f - smoothstep(0.68f, 0.82f, roughness));
                    if (coat_mask > 0.01f)
                    {
                        float coat_rough = 0.46f;
                        float coat_ndf = _DistributionGGX(normal, half_vector, coat_rough);
                        float coat_g = _GeometrySmith(normal, v, l, coat_rough);
                        float coat_fresnel = 0.020f + 0.16f * pow(saturate(1.0f - max(dot(half_vector, v), 0.0f)), 5.0f);
                        float3 coat_tint = lerp(float3(1.0f, 0.98f, 0.95f), saturate(albedo * 1.4f), 0.50f);
                        float3 coat_spec = (coat_ndf * coat_g * coat_fresnel) / (4.0f * max(n_dot_v * n_dot_l, 0.002f)) * coat_tint;

                        float velvet_rim = pow(saturate(1.0f - n_dot_v), 4.0f) * saturate(n_dot_l * 0.65f + 0.35f);
                        float3 velvet_sheen = coat_tint * (velvet_rim * 0.025f);

                        specular_direct += min(coat_spec * 0.09f + velvet_sheen, float3(0.22f, 0.22f, 0.22f)) * (coat_mask * roach_satin_strength);
                    }
                }

                direct = (diffuse_direct + specular_direct) * cb13[1].rgb * (shadow_factor * micro_sh * n_dot_l);
            }
            float translucency = albedo_translucency.w;
            if (translucency > 0 && n_dot_l < 0)
            {
                float3 sss = cb13[1].rgb * shadow_factor * (HenyeyGreensteinPhase(0.4, dot(l, -v)) + HenyeyGreensteinPhase(0.1, dot(l, -v)));
                sss *= translucency * albedo;
                sss *= (1 - FresnelSchlick(max(dot(-normal, l), 0.0), F0, F90));
                direct += sss * 2 * shadow_factor;
            }

            // Stage 2: Foliage Backlit Translucency + Waxy Cuticle Micro-Sheen & Canopy Depth
            if (((stencil_mask & STENCIL_BIT_VEGETATION) != 0) || (mask == G_BUFFER_OBJECT_MASK_GRASS))
            {
                if (enable_foliage_translucency)
                {
                    float back_dot = dot(l, -v);
                    float hg_core = HenyeyGreensteinPhase(0.72f, back_dot);
                    float hg_wide = HenyeyGreensteinPhase(0.25f, back_dot);
                    float hg_foliage = hg_core * 0.55f + hg_wide * 0.85f;
                    float wrap_trans = saturate(-n_dot_l * 0.70f + 0.58f);
                    float leaf_mask = max(translucency, (mask == G_BUFFER_OBJECT_MASK_GRASS) ? 0.50f : 0.34f);

                    float3 chlorophyll_tint = pow(max(albedo, 0.005f), 0.85f) * float3(1.22f, 1.16f, 0.62f);
                    float3 backlit = cb13[1].rgb * shadow_factor * hg_foliage * wrap_trans * leaf_mask * chlorophyll_tint;
                    direct += backlit * (foliage_translucency_strength * 1.40f);
                }

                if (enable_foliage_micro_sheen && n_dot_l > 0.0f && shadow_factor > 0.01f)
                {
                    // Waxy leaf cuticle micro-specular (breaks up flat matte tree canopies with realistic sunlight glints)
                    float leaf_ndf = _DistributionGGX(normal, half_vector, 0.36f);
                    float leaf_f = 0.035f + 0.35f * pow(saturate(1.0f - max(dot(half_vector, v), 0.0f)), 4.0f);
                    float3 leaf_sheen = cb13[1].rgb * (leaf_ndf * leaf_f * 0.09f * shadow_factor * n_dot_l);
                    direct += leaf_sheen;
                }
            }
        }

        r9.xyz = min(r9.xyz, r7.yyy);
        r1.xw = -cb12[0].xy + r4.xy;
        r1.x = dot(r1.xw, r1.xw);
        r1.x = sqrt(r1.x);
        r1.x = saturate(r1.x * cb12[218].x + cb12[218].y);
        r1.w = -1 + cb12[184].z;
        r1.x = r1.x * r1.w + 1;
        r1.w = cb12[183].x + -cb12[183].y;
        r10.xyz = r9.xyz * r1.www + cb12[183].yyy;
        r10.xyz = r10.xyz * r1.xxx;
        r1.w = cb12[184].x + -cb12[184].y;
        r11.xyz = r9.xyz * r1.www + cb12[184].yyy;
        r11.xyz = r11.xyz * r1.xxx;
        r13.xyzw = (int4)r0.xyxy + int4(0, 1, 1, 0);
        r14.xy = r13.zw;
        r14.zw = float2(0, 0);
        r14.xyz = normal_roughness_texture.Load(r14.xyz).xyz;
        r13.zw = float2(0, 0);
        r13.xyz = normal_roughness_texture.Load(r13.xyz).xyz;
        r14.xyz = float3(-0.5, -0.5, -0.5) + r14.xyz;
        r1.x = dot(r14.xyz, r14.xyz);
        r1.x = rsqrt(r1.x);
        r14.xyz = r14.xyz * r1.xxx;
        r13.xyz = float3(-0.5, -0.5, -0.5) + r13.xyz;
        r1.x = dot(r13.xyz, r13.xyz);
        r1.x = rsqrt(r1.x);
        r13.xyz = r13.xyz * r1.xxx;
        r1.x = dot(r3.xyz, r14.xyz);
        r1.w = dot(r3.xyz, r13.xyz);
        r1.x = min(r1.x, r1.w);
        r1.w = 1 + -abs(r1.x);
        r1.w = sqrt(r1.w);
        r2.y = abs(r1.x) * -0.0187292993 + 0.0742610022;
        r2.y = r2.y * abs(r1.x) + -0.212114394;
        r2.y = r2.y * abs(r1.x) + 1.57072878;
        r3.w = r2.y * r1.w;
        r3.w = r3.w * -2 + 3.14159274;
        r1.x = cmp(r1.x < -r1.x);
        r1.x = r1.x ? r3.w : 0;
        r1.x = r2.y * r1.w + r1.x;
        r1.x = 81.4873276 * r1.x;
        r1.x = log2(r1.x);
        // Use bent normal for IBL reflection direction when Bent Normals are enabled
        float3 ibl_normal = enable_bent_normals_so ? bent_normal : r3.xyz;
        r1.w = dot(-r6.xyz, ibl_normal);
        r1.w = r1.w + r1.w;
        r13.xyz = ibl_normal * -r1.www + -r6.xyz;
        r1.w = r2.w * r2.w;
        r1.xw = float2(0.625, 10.5) * r1.xw;
        r1.x = max(r1.w, r1.x);
        r1.w = cmp(r3.z < 0);
        r2.y = r1.w ? 1.000000 : 0;
        r14.xyzw = float4(0.5, -0.5, -0.5, 0.5) * r3.xyxy;
        r3.w = -r2.z * r1.z + 1;
        r3.w = max(0.00100000005, r3.w);
        r14.xy = r14.xy / r3.ww;
        r1.z = r2.z * r1.z + 1;
        r1.z = max(0.00100000005, r1.z);
        r14.zw = r14.zw / r1.zz;
        r14.xyzw = float4(0.5, 0.5, 0.5, 0.5) + r14.xyzw;
        r1.zw = r1.ww ? r14.xy : r14.zw;
        r1.zw = r1.zw * float2(0.666666627, 0.666666627) + float2(0.166666672, 0.166666672);
        r14.x = (int)r2.y;
        r14.y = 0;
        r1.zw = r14.xy + r1.zw;
        r14.xy = float2(0.5, 0.142857149) * r1.zw;
        r15.xyz = cb12[114].xyz * r4.yyy;
        r15.xyz = cb12[113].xyz * r4.xxx + r15.xyz;
        r15.xyz = cb12[115].xyz * r4.zzz + r15.xyz;
        r15.xyz = cb12[116].xyz + r15.xyz;
        r15.xyz = float3(1, 1, 1) + -abs(r15.xyz);
        r1.z = cmp(r7.z != -1.000000);
        if (r1.z != 0)
        {
            r2.yz = asint(cb12[117].yy) & int2(1, 2);
            r1.w = r2.y ? 1 : r7.z;
            r2.y = 1 + -r7.z;
            r2.y = r2.z ? 1 : r2.y;
            r1.w = r2.y * r1.w;
        }
        else
        {
            r1.w = 1;
        }
        r16.xyz = cmp(float3(0, 0, 0) < r15.xyz);
        r2.y = r16.y ? r16.x : 0;
        r2.y = r16.z ? r2.y : 0;
        r2.z = cmp(0 < r1.w);
        r2.y = r2.z ? r2.y : 0;
        if (r2.y != 0)
        {
            r15.xyz = saturate(cb12[112].xyz * r15.xyz);
            r1.w = cb12[111].x * r1.w;
            r1.w = 0.999989986 * r1.w;
            r2.y = r15.x * r15.y;
            r2.y = r2.y * r15.z;
            r2.z = r2.y * r1.w;
            r1.w = r1.w * r2.y + 9.99999975e-006;
            r2.y = cb12[117].x * r2.z;
            r2.z = asint(cb12[122].x);
            r14.z = r2.z * 0.142857149 + r14.y;
            r15.xyz = t6.SampleLevel(s6_s, r14.xz, 0).xyz;
            r15.xyz = r15.xyz * r2.yyy;
            r16.xyz = cb12[119].xyz * r13.yyy;
            r16.xyz = cb12[118].xyz * r13.xxx + r16.xyz;
            r16.xyz = cb12[120].xyz * r13.zzz + r16.xyz;
            r17.xyz = cb12[119].xyz * r4.yyy;
            r17.xyz = cb12[118].xyz * r4.xxx + r17.xyz;
            r17.xyz = cb12[120].xyz * r4.zzz + r17.xyz;
            r17.xyz = cb12[121].xyz + r17.xyz;
            r16.xyz = float3(1, 1, 1) / r16.xyz;
            r18.xyz = -r17.xyz * r16.xyz + r16.xyz;
            r16.xyz = -r17.xyz * r16.xyz + -r16.xyz;
            r16.xyz = max(r18.xyz, r16.xyz);
            r2.z = min(r16.y, r16.z);
            r2.z = min(r16.x, r2.z);
            r16.xyz = r13.xyz * r2.zzz + r4.xyz;
            r16.xyz = -cb12[111].yzw + r16.xyz;
            r2.z = dot(r16.xyz, r16.xyz);
            r2.z = rsqrt(r2.z);
            r16.xyw = r16.xyz * r2.zzz;
            r3.w = cmp(r16.w < 0);
            r4.w = r3.w ? 1.000000 : 0;
            r17.xyzw = float4(0.5, -0.5, -0.5, 0.5) * r16.xyxy;
            r5.w = -r16.z * r2.z + 1;
            r5.w = max(0.00100000005, r5.w);
            r16.xy = r17.xy / r5.ww;
            r2.z = r16.z * r2.z + 1;
            r2.z = max(0.00100000005, r2.z);
            r16.zw = r17.zw / r2.zz;
            r16.xyzw = float4(0.5, 0.5, 0.5, 0.5) + r16.xyzw;
            r16.xy = r3.ww ? r16.xy : r16.zw;
            r16.xy = r16.xy * float2(0.666666627, 0.666666627) + float2(0.166666672, 0.166666672);
            r17.y = asint(cb12[122].x);
            r17.z = (int)r4.w;
            r17.xw = float2(0, 0);
            r16.xy = r17.zw + r16.xy;
            r16.xy = r17.xy + r16.xy;
            r16.xy = float2(0.5, 0.142857149) * r16.xy;
            r16.xyz = t7.SampleLevel(s6_s, r16.xy, r1.x).xyz;
            r16.xyz = r16.xyz * r2.yyy;
        }
        else
        {
            r15.xyz = float3(0, 0, 0);
            r16.xyz = float3(0, 0, 0);
            r1.w = 9.99999975e-006;
        }
        r2.y = cmp(r1.w < 0.999000013);
        if (r2.y != 0)
        {
            r17.xyz = cb12[126].xyz * r4.yyy;
            r17.xyz = cb12[125].xyz * r4.xxx + r17.xyz;
            r17.xyz = cb12[127].xyz * r4.zzz + r17.xyz;
            r17.xyz = cb12[128].xyz + r17.xyz;
            r17.xyz = float3(1, 1, 1) + -abs(r17.xyz);
            if (r1.z != 0)
            {
                r18.xy = asint(cb12[129].yy) & int2(1, 2);
                r2.z = r18.x ? 1 : r7.z;
                r3.w = 1 + -r7.z;
                r3.w = r18.y ? 1 : r3.w;
                r2.z = r3.w * r2.z;
            }
            else
            {
                r2.z = 1;
            }
            r18.xyz = cmp(float3(0, 0, 0) < r17.xyz);
            r3.w = r18.y ? r18.x : 0;
            r3.w = r18.z ? r3.w : 0;
            r4.w = cmp(0 < r2.z);
            r3.w = r4.w ? r3.w : 0;
            if (r3.w != 0)
            {
                r17.xyz = saturate(cb12[124].xyz * r17.xyz);
                r3.w = 1 + -r1.w;
                r2.z = r3.w * r2.z;
                r2.z = cb12[123].x * r2.z;
                r3.w = r17.x * r17.y;
                r3.w = r3.w * r17.z;
                r4.w = r3.w * r2.z;
                r1.w = r2.z * r3.w + r1.w;
                r2.z = cb12[129].x * r4.w;
                r3.w = asint(cb12[134].x);
                r14.w = r3.w * 0.142857149 + r14.y;
                r17.xyz = t6.SampleLevel(s6_s, r14.xw, 0).xyz;
                r15.xyz = r2.zzz * r17.xyz + r15.xyz;
                r17.xyz = cb12[131].xyz * r13.yyy;
                r17.xyz = cb12[130].xyz * r13.xxx + r17.xyz;
                r17.xyz = cb12[132].xyz * r13.zzz + r17.xyz;
                r18.xyz = cb12[131].xyz * r4.yyy;
                r18.xyz = cb12[130].xyz * r4.xxx + r18.xyz;
                r18.xyz = cb12[132].xyz * r4.zzz + r18.xyz;
                r18.xyz = cb12[133].xyz + r18.xyz;
                r17.xyz = float3(1, 1, 1) / r17.xyz;
                r19.xyz = -r18.xyz * r17.xyz + r17.xyz;
                r17.xyz = -r18.xyz * r17.xyz + -r17.xyz;
                r17.xyz = max(r19.xyz, r17.xyz);
                r3.w = min(r17.y, r17.z);
                r3.w = min(r17.x, r3.w);
                r17.xyz = r13.xyz * r3.www + r4.xyz;
                r17.xyz = -cb12[123].yzw + r17.xyz;
                r3.w = dot(r17.xyz, r17.xyz);
                r3.w = rsqrt(r3.w);
                r17.xyw = r17.xyz * r3.www;
                r4.w = cmp(r17.w < 0);
                r5.w = r4.w ? 1.000000 : 0;
                r18.xyzw = float4(0.5, -0.5, -0.5, 0.5) * r17.xyxy;
                r6.w = -r17.z * r3.w + 1;
                r6.w = max(0.00100000005, r6.w);
                r14.zw = r18.xy / r6.ww;
                r14.zw = float2(0.5, 0.5) + r14.zw;
                r3.w = r17.z * r3.w + 1;
                r3.w = max(0.00100000005, r3.w);
                r17.xy = r18.zw / r3.ww;
                r17.xy = float2(0.5, 0.5) + r17.xy;
                r14.zw = r4.ww ? r14.zw : r17.xy;
                r14.zw = r14.zw * float2(0.666666627, 0.666666627) + float2(0.166666672, 0.166666672);
                r17.y = asint(cb12[134].x);
                r17.z = (int)r5.w;
                r17.xw = float2(0, 0);
                r14.zw = r17.zw + r14.zw;
                r14.zw = r17.xy + r14.zw;
                r14.zw = float2(0.5, 0.142857149) * r14.zw;
                r17.xyz = t7.SampleLevel(s6_s, r14.zw, r1.x).xyz;
                r16.xyz = r2.zzz * r17.xyz + r16.xyz;
            }
        }
        r2.z = cmp(r1.w < 0.999000013);
        r2.y = r2.z ? r2.y : 0;
        if (r2.y != 0)
        {
            r17.xyz = cb12[138].xyz * r4.yyy;
            r17.xyz = cb12[137].xyz * r4.xxx + r17.xyz;
            r17.xyz = cb12[139].xyz * r4.zzz + r17.xyz;
            r17.xyz = cb12[140].xyz + r17.xyz;
            r17.xyz = float3(1, 1, 1) + -abs(r17.xyz);
            if (r1.z != 0)
            {
                r14.zw = asint(cb12[141].yy) & int2(1, 2);
                r2.z = r14.z ? 1 : r7.z;
                r3.w = 1 + -r7.z;
                r3.w = r14.w ? 1 : r3.w;
                r2.z = r3.w * r2.z;
            }
            else
            {
                r2.z = 1;
            }
            r18.xyz = cmp(float3(0, 0, 0) < r17.xyz);
            r3.w = r18.y ? r18.x : 0;
            r3.w = r18.z ? r3.w : 0;
            r4.w = cmp(0 < r2.z);
            r3.w = r4.w ? r3.w : 0;
            if (r3.w != 0)
            {
                r17.xyz = saturate(cb12[136].xyz * r17.xyz);
                r3.w = 1 + -r1.w;
                r2.z = r3.w * r2.z;
                r2.z = cb12[135].x * r2.z;
                r3.w = r17.x * r17.y;
                r3.w = r3.w * r17.z;
                r4.w = r3.w * r2.z;
                r1.w = r2.z * r3.w + r1.w;
                r2.z = cb12[141].x * r4.w;
                r3.w = asint(cb12[146].x);
                r17.y = r3.w * 0.142857149 + r14.y;
                r17.x = r14.x;
                r17.xyz = t6.SampleLevel(s6_s, r17.xy, 0).xyz;
                r15.xyz = r2.zzz * r17.xyz + r15.xyz;
                r17.xyz = cb12[143].xyz * r13.yyy;
                r17.xyz = cb12[142].xyz * r13.xxx + r17.xyz;
                r17.xyz = cb12[144].xyz * r13.zzz + r17.xyz;
                r18.xyz = cb12[143].xyz * r4.yyy;
                r18.xyz = cb12[142].xyz * r4.xxx + r18.xyz;
                r18.xyz = cb12[144].xyz * r4.zzz + r18.xyz;
                r18.xyz = cb12[145].xyz + r18.xyz;
                r17.xyz = float3(1, 1, 1) / r17.xyz;
                r19.xyz = -r18.xyz * r17.xyz + r17.xyz;
                r17.xyz = -r18.xyz * r17.xyz + -r17.xyz;
                r17.xyz = max(r19.xyz, r17.xyz);
                r3.w = min(r17.y, r17.z);
                r3.w = min(r17.x, r3.w);
                r17.xyz = r13.xyz * r3.www + r4.xyz;
                r17.xyz = -cb12[135].yzw + r17.xyz;
                r3.w = dot(r17.xyz, r17.xyz);
                r3.w = rsqrt(r3.w);
                r17.xyw = r17.xyz * r3.www;
                r4.w = cmp(r17.w < 0);
                r5.w = r4.w ? 1.000000 : 0;
                r18.xyzw = float4(0.5, -0.5, -0.5, 0.5) * r17.xyxy;
                r6.w = -r17.z * r3.w + 1;
                r6.w = max(0.00100000005, r6.w);
                r14.zw = r18.xy / r6.ww;
                r14.zw = float2(0.5, 0.5) + r14.zw;
                r3.w = r17.z * r3.w + 1;
                r3.w = max(0.00100000005, r3.w);
                r17.xy = r18.zw / r3.ww;
                r17.xy = float2(0.5, 0.5) + r17.xy;
                r14.zw = r4.ww ? r14.zw : r17.xy;
                r14.zw = r14.zw * float2(0.666666627, 0.666666627) + float2(0.166666672, 0.166666672);
                r17.y = asint(cb12[146].x);
                r17.z = (int)r5.w;
                r17.xw = float2(0, 0);
                r14.zw = r17.zw + r14.zw;
                r14.zw = r17.xy + r14.zw;
                r14.zw = float2(0.5, 0.142857149) * r14.zw;
                r17.xyz = t7.SampleLevel(s6_s, r14.zw, r1.x).xyz;
                r16.xyz = r2.zzz * r17.xyz + r16.xyz;
            }
        }
        r2.z = cmp(r1.w < 0.999000013);
        r2.y = r2.z ? r2.y : 0;
        if (r2.y != 0)
        {
            r17.xyz = cb12[150].xyz * r4.yyy;
            r17.xyz = cb12[149].xyz * r4.xxx + r17.xyz;
            r17.xyz = cb12[151].xyz * r4.zzz + r17.xyz;
            r17.xyz = cb12[152].xyz + r17.xyz;
            r17.xyz = float3(1, 1, 1) + -abs(r17.xyz);
            if (r1.z != 0)
            {
                r14.zw = asint(cb12[153].yy) & int2(1, 2);
                r2.z = r14.z ? 1 : r7.z;
                r3.w = 1 + -r7.z;
                r3.w = r14.w ? 1 : r3.w;
                r2.z = r3.w * r2.z;
            }
            else
            {
                r2.z = 1;
            }
            r18.xyz = cmp(float3(0, 0, 0) < r17.xyz);
            r3.w = r18.y ? r18.x : 0;
            r3.w = r18.z ? r3.w : 0;
            r4.w = cmp(0 < r2.z);
            r3.w = r4.w ? r3.w : 0;
            if (r3.w != 0)
            {
                r17.xyz = saturate(cb12[148].xyz * r17.xyz);
                r3.w = 1 + -r1.w;
                r2.z = r3.w * r2.z;
                r2.z = cb12[147].x * r2.z;
                r3.w = r17.x * r17.y;
                r3.w = r3.w * r17.z;
                r4.w = r3.w * r2.z;
                r1.w = r2.z * r3.w + r1.w;
                r2.z = cb12[153].x * r4.w;
                r3.w = asint(cb12[158].x);
                r17.y = r3.w * 0.142857149 + r14.y;
                r17.x = r14.x;
                r17.xyz = t6.SampleLevel(s6_s, r17.xy, 0).xyz;
                r15.xyz = r2.zzz * r17.xyz + r15.xyz;
                r17.xyz = cb12[155].xyz * r13.yyy;
                r17.xyz = cb12[154].xyz * r13.xxx + r17.xyz;
                r17.xyz = cb12[156].xyz * r13.zzz + r17.xyz;
                r18.xyz = cb12[155].xyz * r4.yyy;
                r18.xyz = cb12[154].xyz * r4.xxx + r18.xyz;
                r18.xyz = cb12[156].xyz * r4.zzz + r18.xyz;
                r18.xyz = cb12[157].xyz + r18.xyz;
                r17.xyz = float3(1, 1, 1) / r17.xyz;
                r19.xyz = -r18.xyz * r17.xyz + r17.xyz;
                r17.xyz = -r18.xyz * r17.xyz + -r17.xyz;
                r17.xyz = max(r19.xyz, r17.xyz);
                r3.w = min(r17.y, r17.z);
                r3.w = min(r17.x, r3.w);
                r17.xyz = r13.xyz * r3.www + r4.xyz;
                r17.xyz = -cb12[147].yzw + r17.xyz;
                r3.w = dot(r17.xyz, r17.xyz);
                r3.w = rsqrt(r3.w);
                r17.xyw = r17.xyz * r3.www;
                r4.w = cmp(r17.w < 0);
                r5.w = r4.w ? 1.000000 : 0;
                r18.xyzw = float4(0.5, -0.5, -0.5, 0.5) * r17.xyxy;
                r6.w = -r17.z * r3.w + 1;
                r6.w = max(0.00100000005, r6.w);
                r14.zw = r18.xy / r6.ww;
                r14.zw = float2(0.5, 0.5) + r14.zw;
                r3.w = r17.z * r3.w + 1;
                r3.w = max(0.00100000005, r3.w);
                r17.xy = r18.zw / r3.ww;
                r17.xy = float2(0.5, 0.5) + r17.xy;
                r14.zw = r4.ww ? r14.zw : r17.xy;
                r14.zw = r14.zw * float2(0.666666627, 0.666666627) + float2(0.166666672, 0.166666672);
                r17.y = asint(cb12[158].x);
                r17.z = (int)r5.w;
                r17.xw = float2(0, 0);
                r14.zw = r17.zw + r14.zw;
                r14.zw = r17.xy + r14.zw;
                r14.zw = float2(0.5, 0.142857149) * r14.zw;
                r17.xyz = t7.SampleLevel(s6_s, r14.zw, r1.x).xyz;
                r16.xyz = r2.zzz * r17.xyz + r16.xyz;
            }
        }
        r2.z = cmp(r1.w < 0.999000013);
        r2.y = r2.z ? r2.y : 0;
        if (r2.y != 0)
        {
            r17.xyz = cb12[162].xyz * r4.yyy;
            r17.xyz = cb12[161].xyz * r4.xxx + r17.xyz;
            r17.xyz = cb12[163].xyz * r4.zzz + r17.xyz;
            r17.xyz = cb12[164].xyz + r17.xyz;
            r17.xyz = float3(1, 1, 1) + -abs(r17.xyz);
            if (r1.z != 0)
            {
                r14.zw = asint(cb12[165].yy) & int2(1, 2);
                r2.z = r14.z ? 1 : r7.z;
                r3.w = 1 + -r7.z;
                r3.w = r14.w ? 1 : r3.w;
                r2.z = r3.w * r2.z;
            }
            else
            {
                r2.z = 1;
            }
            r18.xyz = cmp(float3(0, 0, 0) < r17.xyz);
            r3.w = r18.y ? r18.x : 0;
            r3.w = r18.z ? r3.w : 0;
            r4.w = cmp(0 < r2.z);
            r3.w = r4.w ? r3.w : 0;
            if (r3.w != 0)
            {
                r17.xyz = saturate(cb12[160].xyz * r17.xyz);
                r3.w = 1 + -r1.w;
                r2.z = r3.w * r2.z;
                r2.z = cb12[159].x * r2.z;
                r3.w = r17.x * r17.y;
                r3.w = r3.w * r17.z;
                r4.w = r3.w * r2.z;
                r1.w = r2.z * r3.w + r1.w;
                r2.z = cb12[165].x * r4.w;
                r3.w = asint(cb12[170].x);
                r17.y = r3.w * 0.142857149 + r14.y;
                r17.x = r14.x;
                r17.xyz = t6.SampleLevel(s6_s, r17.xy, 0).xyz;
                r15.xyz = r2.zzz * r17.xyz + r15.xyz;
                r17.xyz = cb12[167].xyz * r13.yyy;
                r17.xyz = cb12[166].xyz * r13.xxx + r17.xyz;
                r17.xyz = cb12[168].xyz * r13.zzz + r17.xyz;
                r18.xyz = cb12[167].xyz * r4.yyy;
                r18.xyz = cb12[166].xyz * r4.xxx + r18.xyz;
                r18.xyz = cb12[168].xyz * r4.zzz + r18.xyz;
                r18.xyz = cb12[169].xyz + r18.xyz;
                r17.xyz = float3(1, 1, 1) / r17.xyz;
                r19.xyz = -r18.xyz * r17.xyz + r17.xyz;
                r17.xyz = -r18.xyz * r17.xyz + -r17.xyz;
                r17.xyz = max(r19.xyz, r17.xyz);
                r3.w = min(r17.y, r17.z);
                r3.w = min(r17.x, r3.w);
                r17.xyz = r13.xyz * r3.www + r4.xyz;
                r17.xyz = -cb12[159].yzw + r17.xyz;
                r3.w = dot(r17.xyz, r17.xyz);
                r3.w = rsqrt(r3.w);
                r17.xyw = r17.xyz * r3.www;
                r4.w = cmp(r17.w < 0);
                r5.w = r4.w ? 1.000000 : 0;
                r18.xyzw = float4(0.5, -0.5, -0.5, 0.5) * r17.xyxy;
                r6.w = -r17.z * r3.w + 1;
                r6.w = max(0.00100000005, r6.w);
                r14.zw = r18.xy / r6.ww;
                r14.zw = float2(0.5, 0.5) + r14.zw;
                r3.w = r17.z * r3.w + 1;
                r3.w = max(0.00100000005, r3.w);
                r17.xy = r18.zw / r3.ww;
                r17.xy = float2(0.5, 0.5) + r17.xy;
                r14.zw = r4.ww ? r14.zw : r17.xy;
                r14.zw = r14.zw * float2(0.666666627, 0.666666627) + float2(0.166666672, 0.166666672);
                r17.y = asint(cb12[170].x);
                r17.z = (int)r5.w;
                r17.xw = float2(0, 0);
                r14.zw = r17.zw + r14.zw;
                r14.zw = r17.xy + r14.zw;
                r14.zw = float2(0.5, 0.142857149) * r14.zw;
                r17.xyz = t7.SampleLevel(s6_s, r14.zw, r1.x).xyz;
                r16.xyz = r2.zzz * r17.xyz + r16.xyz;
            }
        }
        r2.z = cmp(r1.w < 0.999000013);
        r2.y = r2.z ? r2.y : 0;
        if (r2.y != 0)
        {
            r17.xyz = cb12[174].xyz * r4.yyy;
            r17.xyz = cb12[173].xyz * r4.xxx + r17.xyz;
            r17.xyz = cb12[175].xyz * r4.zzz + r17.xyz;
            r17.xyz = cb12[176].xyz + r17.xyz;
            r17.xyz = float3(1, 1, 1) + -abs(r17.xyz);
            if (r1.z != 0)
            {
                r2.yz = asint(cb12[177].yy) & int2(1, 2);
                r1.z = r2.y ? 1 : r7.z;
                r2.y = 1 + -r7.z;
                r2.y = r2.z ? 1 : r2.y;
                r1.z = r2.y * r1.z;
            }
            else
            {
                r1.z = 1;
            }
            r18.xyz = cmp(float3(0, 0, 0) < r17.xyz);
            r2.y = r18.y ? r18.x : 0;
            r2.y = r18.z ? r2.y : 0;
            r2.z = cmp(0 < r1.z);
            r2.y = r2.z ? r2.y : 0;
            if (r2.y != 0)
            {
                r17.xyz = saturate(cb12[172].xyz * r17.xyz);
                r2.y = 1 + -r1.w;
                r1.z = r2.y * r1.z;
                r1.z = cb12[171].x * r1.z;
                r2.y = r17.x * r17.y;
                r2.y = r2.y * r17.z;
                r2.z = r2.y * r1.z;
                r1.w = r1.z * r2.y + r1.w;
                r1.z = cb12[177].x * r2.z;
                r2.y = asint(cb12[182].x);
                r17.y = r2.y * 0.142857149 + r14.y;
                r17.x = r14.x;
                r17.xyz = t6.SampleLevel(s6_s, r17.xy, 0).xyz;
                r15.xyz = r1.zzz * r17.xyz + r15.xyz;
                r17.xyz = cb12[179].xyz * r13.yyy;
                r17.xyz = cb12[178].xyz * r13.xxx + r17.xyz;
                r17.xyz = cb12[180].xyz * r13.zzz + r17.xyz;
                r18.xyz = cb12[179].xyz * r4.yyy;
                r18.xyz = cb12[178].xyz * r4.xxx + r18.xyz;
                r18.xyz = cb12[180].xyz * r4.zzz + r18.xyz;
                r18.xyz = cb12[181].xyz + r18.xyz;
                r17.xyz = float3(1, 1, 1) / r17.xyz;
                r19.xyz = -r18.xyz * r17.xyz + r17.xyz;
                r17.xyz = -r18.xyz * r17.xyz + -r17.xyz;
                r17.xyz = max(r19.xyz, r17.xyz);
                r2.y = min(r17.y, r17.z);
                r2.y = min(r17.x, r2.y);
                r4.xyz = r13.xyz * r2.yyy + r4.xyz;
                r4.xyz = -cb12[171].yzw + r4.xyz;
                r2.y = dot(r4.xyz, r4.xyz);
                r2.y = rsqrt(r2.y);
                r4.xyw = r4.xyz * r2.yyy;
                r2.z = cmp(r4.w < 0);
                r3.w = r2.z ? 1.000000 : 0;
                r17.xyzw = float4(0.5, -0.5, -0.5, 0.5) * r4.xyxy;
                r4.x = -r4.z * r2.y + 1;
                r4.x = max(0.00100000005, r4.x);
                r4.xy = r17.xy / r4.xx;
                r2.y = r4.z * r2.y + 1;
                r2.y = max(0.00100000005, r2.y);
                r4.zw = r17.zw / r2.yy;
                r4.xyzw = float4(0.5, 0.5, 0.5, 0.5) + r4.xyzw;
                r2.yz = r2.zz ? r4.xy : r4.zw;
                r2.yz = r2.yz * float2(0.666666627, 0.666666627) + float2(0.166666672, 0.166666672);
                r4.y = asint(cb12[182].x);
                r4.z = (int)r3.w;
                r4.xw = float2(0, 0);
                r2.yz = r4.zw + r2.yz;
                r2.yz = r4.xy + r2.yz;
                r2.yz = float2(0.5, 0.142857149) * r2.yz;
                r4.xyz = t7.SampleLevel(s6_s, r2.yz, r1.x).xyz;
                r16.xyz = r1.zzz * r4.xyz + r16.xyz;
            }
        }
        r1.z = cmp(r1.w < 0.999000013);
        if (r1.z != 0)
        {
            r1.z = 1 + -r1.w;
            r2.y = cb12[99].x * r1.z;
            r1.w = r1.z * cb12[99].x + r1.w;
            r1.z = cb12[105].x * r2.y;
            r2.y = asint(cb12[110].x);
            r14.y = r2.y * 0.142857149 + r14.y;
            r4.xyz = t6.SampleLevel(s6_s, r14.xy, 0).xyz;
            r15.xyz = r1.zzz * r4.xyz + r15.xyz;
            r2.y = cmp(r13.z < 0);
            r2.z = r2.y ? 1.000000 : 0;
            r4.xyzw = float4(0.5, -0.5, -0.5, 0.5) * r13.xyxy;
            r3.w = 1 + -r13.z;
            r3.w = max(0.00100000005, r3.w);
            r4.xy = r4.xy / r3.ww;
            r3.w = 1 + r13.z;
            r3.w = max(0.00100000005, r3.w);
            r4.zw = r4.zw / r3.ww;
            r4.xyzw = float4(0.5, 0.5, 0.5, 0.5) + r4.xyzw;
            r4.xy = r2.yy ? r4.xy : r4.zw;
            r4.xy = r4.xy * float2(0.666666627, 0.666666627) + float2(0.166666672, 0.166666672);
            r13.y = asint(cb12[110].x);
            r13.z = (int)r2.z;
            r13.xw = float2(0, 0);
            r2.yz = r13.zw + r4.xy;
            r2.yz = r13.xy + r2.yz;
            r2.yz = float2(0.5, 0.142857149) * r2.yz;
            r4.xyz = t7.SampleLevel(s6_s, r2.yz, r1.x).xyz;
            r16.xyz = r1.zzz * r4.xyz + r16.xyz;
        }
        r1.x = 1 / r1.w;
        r4.xyz = r15.xyz * r1.xxx;
        r1.xzw = r16.xyz * r1.xxx;
        r2.y = stencil_texture.Load(r0.xyw).y;
        r2.y = (int)r2.y & 2;
        r7.yz = cb13[54].xz + -cb13[54].yw;
        r13.xyz = r9.xyz * r7.yyy + cb13[54].yyy;
        r9.xyz = r9.xyz * r7.zzz + cb13[54].www;
        r13.xyz = r13.xyz * r4.xyz;
        r9.xyz = r9.xyz * r1.xzw;
        r4.xyz = r2.yyy ? r13.xyz : r4.xyz;
        r1.xzw = r2.yyy ? r9.xyz : r1.xzw;
        r9.xyz = cb12[183].zzz * r12.xyz;
        r5.xyz = cb12[183].www * r5.xyz;
        r4.xyz = r10.xyz * r4.xyz;
        r2.y = dot(r3.xyz, r6.xyz);
        r2.y = max(abs(r2.y), abs(r2.y));
        r2.y = 1 + -r2.y;
        r2.y = max(0, r2.y);
        r2.z = r2.y * r2.y;
        r2.z = r2.z * r2.z;
        r2.y = r2.z * r2.y;
        r2.z = 1 + -r2.w;
        r2.x = min(cb13[56].y, r2.x);
        r3.xyz = float3(1, 1, 1) + -r8.xyz;
        r3.xyz = max(float3(0, 0, 0), r3.xyz);
        r3.xyz = r3.xyz * r2.xxx;
        r2.xyw = r3.xyz * r2.yyy;
        r3.x = 1 + cb13[56].w;
        r2.z = -cb13[56].w * r2.z + r3.x;
        r2.xyz = r2.xyw / r2.zzz;
        r2.xyz = r8.xyz + r2.xyz;
        r3.xyz = float3(1, 1, 1) + -r2.xyz;
        r3.xyz = r4.xyz * r3.xyz;
        r1.xzw = r11.xyz * r1.xzw;
        r1.xzw = r1.xzw * r2.xyz;
        r2.xyz = saturate(r7.xxx * cb12[186].xyz + cb12[187].xyz);
        r2.w = -1 + cb12[69].z;
        r1.y = r1.y * r2.w + 1;
        r2.xyz = float3(-1, -1, -1) + r2.xyz;
        r2.xyz = r1.yyy * r2.xyz + float3(1, 1, 1);
        r4.xyz = r7.www * r2.xyz;
        r2.xyz = cb12[69].xxx * r2.xyz + cb12[69].yyy;
        r3.xyz = r4.xyz * r3.xyz;
        r1.xyz = r4.xyz * r1.xzw;

        // Bent Normals + Specular Occlusion:
        // Preserves crisp specular detail AND Witcher 3's natural sunlit foliage/grass brightness (never crushes darks!)
        if (enable_bent_normals_so)
        {
            bool is_veg_ambient = ((stencil_mask & STENCIL_BIT_VEGETATION) != 0) || (mask == G_BUFFER_OBJECT_MASK_GRASS);
            float n_dot_v_so = saturate(dot(normal, v));
            float combined_ao = saturate(min(r7.x, horizon_ao));
            float so = ComputeSpecularOcclusion(n_dot_v_so, combined_ao, roughness);
            float final_so = lerp(1.0f, max(so, lerp(0.28f, 0.52f, metalness)), saturate(specular_occlusion_strength * (is_veg_ambient ? 0.35f : 0.72f)));
            r1.xyz *= final_so;

            // Gentle crevice depth relief (avoids over-darkening grass, bushes, rocks & Geralt's back!)
            float cavity_contrast = is_veg_ambient ? lerp(0.92f, 1.04f, combined_ao) : lerp(0.82f, 1.05f, combined_ao);
            r3.xyz *= lerp(1.0f, cavity_contrast, saturate(bent_normal_strength * 0.65f));

            // Subtle Hemisphere Shading Depth with Bent Normals
            if (enable_bent_hemi_ambient && bent_hemi_strength > 0.005f)
            {
                float hemi_t = saturate(bent_normal.z * 0.5f + 0.5f);
                float hemi_shade = is_veg_ambient ? lerp(0.92f, 1.08f, hemi_t) : lerp(0.88f, 1.10f, hemi_t);
                r3.xyz *= lerp(1.0f, hemi_shade, saturate(bent_hemi_strength * 0.65f));
            }
        }

        // Subtle Nighttime Object Rim & Grazing Moonlight Scatter (when sun is below horizon)
        if (enable_night_rim && night_rim_strength > 0.005f)
        {
            float night_factor = 1.0f - smoothstep(-0.04f, 0.14f, cb13[0].z);
            if (night_factor > 0.01f)
            {
                float n_dot_v_nr = saturate(dot(normal, v));
                float rim = pow(1.0f - n_dot_v_nr, 3.2f) * smoothstep(-0.25f, 0.65f, normal.z);
                float3 moon_rim_col = float3(0.14f, 0.20f, 0.34f) * (rim * night_factor * night_rim_strength * 0.18f * lerp(0.35f, 1.0f, saturate(exterior_lighting_scale)));
                r1.xyz += moon_rim_col * saturate(r7.x * 0.8f + 0.2f);
            }
        }

        // Stage 1: Cloud shadows preserve 100% of lighting mod ambient hue (no artificial blue tint!)
        if (enable_cloud_shadows && cloud_shadow < 0.995f)
        {
            float cloud_shade_amt = saturate(1.0f - cloud_shadow);
            r3.xyz *= (1.0f - cloud_shade_amt * 0.06f);
        }

        // Stage 2: Very Subtle Satin Coat ambient grazing Fresnel sheen (restrained & dry on normal clothing)
        if (enable_roach_satin_coat && ((stencil_mask & STENCIL_BIT_CHARACTER) != 0) && ((stencil_mask & STENCIL_BIT_CHARACTER_HAIR_SKIN) == 0))
        {
            float coat_mask_amb = (1.0f - metalness) * smoothstep(0.32f, 0.48f, roughness) * (1.0f - smoothstep(0.68f, 0.82f, roughness));
            float rim_fresnel = pow(saturate(1.0f - saturate(dot(normal, v))), 4.2f);
            r1.xyz *= (1.0f + rim_fresnel * coat_mask_amb * roach_satin_strength * 0.10f);
        }

        // Stage 2: Subtle E3 Albedo-Tinted Grazing Sky Sheen on damp ground, grass & bark (never overbrightens sunlit earth!)
        if (enable_e3_glossy_ground && e3_ground_fresnel_boost > 0.005f)
        {
            bool is_e3_bark_or_veg = (stencil_mask & STENCIL_BIT_VEGETATION) != 0;
            if (is_e3_ground_or_grass || is_e3_bark_or_veg)
            {
                float n_dot_v_sh = saturate(dot(normal, v));
                float sky_facing = smoothstep(0.20f, 0.88f, normal.z);
                float grazing = pow(1.0f - n_dot_v_sh, is_e3_ground_or_grass ? 4.0f : 4.4f);
                float ext_ao = saturate(r7.x * horizon_ao) * saturate(exterior_lighting_scale);
                float day_sky = saturate(cb13[0].z * 4.5f + 0.20f);

                float3 surf_srgb = is_e3_ground_or_grass ? e3_ground_albedo_srgb : albedo_translucency_texture.Load(r0.xyw).xyz;
                float3 surf_lin = pow(max(surf_srgb, 0.004f), 2.2f);
                float surf_max = max(Max3(surf_lin), 0.04f);
                float3 albedo_tint = lerp(float3(1.0f, 1.0f, 1.0f), saturate(surf_lin / surf_max), 0.78f);

                float sky_luma = clamp(Luminance(cb12[195].rgb), 0.08f, 0.75f);
                float3 sky_base = lerp(cb12[195].rgb, sky_luma.xxx, 0.30f);
                float3 tinted_sheen_col = sky_base * albedo_tint;

                float surf_scale = is_e3_ground_or_grass ? (is_e3_grass ? 0.020f : 0.032f) : 0.022f;
                float smooth_bonus = lerp(0.45f, 1.05f, saturate(1.0f - roughness));

                float3 raw_sheen = tinted_sheen_col * (grazing * sky_facing * ext_ao * day_sky * surf_scale * smooth_bonus * e3_ground_fresnel_boost);

                float surf_luma = Luminance(surf_lin);
                float max_add = 0.08f + surf_luma * 0.22f;
                float add_luma = max(Luminance(raw_sheen), 1e-5f);
                float capped_luma = max_add * (add_luma / (add_luma + max_add));
                float3 final_sheen = raw_sheen * (capped_luma / add_luma);

                r1.xyz *= (1.0f + min(0.08f, e3_grazing_boost_factor * 0.08f * ext_ao));
                r1.xyz += final_sheen;
            }
        }

        r4.xyz = r9.xyz * r2.xyz;
        r2.xyz = r5.xyz * r2.xyz;

        // modify direct lighting
        float3 directional_light_scale = GetUnderwaterDirectionalLightScale(water_depth, world_position);
        r2.xyz *= directional_light_scale;
        r4.xyz *= directional_light_scale;
        direct *= directional_light_scale; 

        UnderwaterModifyAmbientLighting(water_depth, exterior_lighting_scale, r3.rgb, r1.rgb);
    }
    else
    {
        r3.xyz = float3(0, 0, 0);
        r4.xyz = float3(0, 0, 0);
        r2.xyz = float3(0, 0, 0);
        r1.xyz = float3(0, 0, 0);
    }

    [branch]
    if (enable_pbr_lighting) 
    {
        // remove direct light computed by the original shader
        r4.xyz = 0;
        r2.xyz = 0;
    }

    r5.xyz = albedo_translucency_texture.Load(r0.xyz).xyz;
    r5.xyz = log2(r5.xyz);
    r5.xyz = float3(2.20000005, 2.20000005, 2.20000005) * r5.xyz;
    r5.xyz = exp2(r5.xyz);

    // reduce albedo to simulate wetness (waterline + dynamic rain wetness/puddles)
    r5.rgb *= lerp(1, albedo_scale, smoothstep(-0.07, 0.03, water_depth));
    if (r1.y != 0)
    {
        r5.rgb *= rain_albedo_darken;
    }

    r3.xyz = r4.xyz + r3.xyz;
    r3.xyz = max(float3(0, 0, 0), r3.xyz);
    r1.xyz = r2.xyz + r1.xyz;
    r1.xyz = max(float3(0, 0, 0), r1.xyz);
    r1.xyz = r5.xyz * r3.xyz + r1.xyz;
    r1.w = 1;

    output[thread_id.xy] = r1.xyzw + float4(direct, 0);
}
