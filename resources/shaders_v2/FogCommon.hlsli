#ifndef FOG_COMMON_HLSLI
#define FOG_COMMON_HLSLI

#include "GameData.hlsli"
#include "CustomData.hlsli"

struct FogResult
{
    float4 paramsFog;
    float4 paramsAerial;
};

float4 SelectDensityParams(const bool isSky)
{
    if (isSky)
        return fogDensityParamsSky;
    else
        return fogDensityParamsScene;
}

FogResult CalculateFog(float3 fragPosWorldSpace, float ao, const bool isSky)
{
    float3 camPos = cameraPosition.xyz;
    float fogStartDist = near_plane;
    float3 GlobalLightDirection = fogSunDir;
    
    float4 density_params = SelectDensityParams(isSky);

    float density = density_params.x;
    float dist_clamp = fogBaseParams.z;
    float final_exp_fog = fogBaseParams.w;
    float final_exp_aerial = aerialParams.x;

    float3 frag_vec = fragPosWorldSpace.xyz - camPos.xyz;
    float frag_dist = length(frag_vec);
    
    float3 frag_dir = frag_vec / frag_dist;
    
    camPos += frag_dir * fogStartDist;
    frag_dist = max(0, frag_dist - fogStartDist);

    frag_dist = (isSky) ? dist_clamp : min(dist_clamp, frag_dist);
    frag_vec = frag_dir * frag_dist;

    const float inv_num_samples = 1.0 / 16;
    float3 frag_step = frag_vec * inv_num_samples;
    float density_sample_scale = frag_dist * density * inv_num_samples;
    float dot_fragDirSunDir = dot(GlobalLightDirection.xyz, frag_dir);

    float density_factor = 1.0;
    {
        float density_shift = fogBaseParams.x;

        float fc_t = dot_fragDirSunDir;
        fc_t = (fc_t + density_shift) / (1.0 + density_shift);
        fc_t = saturate(fc_t);
        density_factor = lerp(density_params.z, density_params.y, fc_t);
    }

    float3 curr_col_fog;
    float3 curr_col_aerial;
    {
        float _dot = dot_fragDirSunDir;

        float _dd = _dot;
        {
            const float _distOffset = -150;
            const float _distRange = 500;
            const float _mul = 1.0 / _distRange;
            const float _bias = _distOffset * _mul;

            _dd = abs(_dd);
            _dd *= _dd;
            _dd *= saturate(frag_dist * _mul + _bias);
        }

        curr_col_fog = lerp(fogColorMiddle.xyz, (_dot > 0.0f ? fogColorFront.xyz : fogColorBack.xyz), _dd);
        curr_col_aerial = lerp(aerialColorMiddle.xyz, (_dot > 0.0f ? aerialColorFront.xyz : aerialColorBack.xyz), _dd);
    }

    float fog_amount = 1;
    float fog_amount_scale = 0;
    [branch]
    if (frag_dist >= aerialParams.y)
    {
        float curr_pos_z_base = (camPos.z + fogBaseParams.y) * density_factor;
        float curr_pos_z_step = frag_step.z * density_factor;

        [unroll]
        for (int i = 16; i > 0; --i)
        {
            fog_amount *= 1 - saturate(density_sample_scale / (1 + max(0.0, curr_pos_z_base + (i) * curr_pos_z_step)));
        }

        fog_amount = 1 - fog_amount;
        fog_amount_scale = saturate((frag_dist - aerialParams.y) * aerialParams.z);
    }

    FogResult ret;

    ret.paramsFog = float4(curr_col_fog, fog_amount_scale * pow(abs(fog_amount), final_exp_fog));
    ret.paramsAerial = float4(curr_col_aerial, fog_amount_scale * pow(abs(fog_amount), final_exp_aerial));
        
    // Override
    float fog_influence = ret.paramsFog.w; // r0.w

    float override1ColorScale = fogCustomRangesEnv0.x;
    float override1ColorBias = fogCustomRangesEnv0.y;
    float3 override1Color = fogCustomValuesEnv0.rgb;
	
    float override1InfluenceScale = fogCustomRangesEnv0.z;
    float override1InfluenceBias = fogCustomRangesEnv0.w;
    float override1Influence = fogCustomValuesEnv0.w;
	
	
    float override1ColorAmount = saturate(fog_influence * override1ColorScale + override1ColorBias);
    float override1InfluenceAmount = saturate(fog_influence * override1InfluenceScale + override1InfluenceBias);
    
    float4 paramsFogOverride;
    paramsFogOverride.rgb = lerp(curr_col_fog, override1Color, override1ColorAmount); // ***r5.xyz  
    

    float param1 = lerp(1.0, override1Influence, override1InfluenceAmount); // r0.x
    paramsFogOverride.w = saturate(fog_influence * param1); // ** r5.w

	
    const float extraFogOverride = mostImportantEnvsBlendParams.x;
	
    [branch] 
    if (extraFogOverride > 0.0)
    {
        float override2ColorScale = fogCustomRangesEnv1.x;
        float override2ColorBias = fogCustomRangesEnv1.y;
        float3 override2Color = fogCustomValuesEnv1.rgb;
	
        float override2InfluenceScale = fogCustomRangesEnv1.z;
        float override2InfluenceBias = fogCustomRangesEnv1.w;
        float override2Influence = fogCustomValuesEnv1.w;
		
        float override2ColorAmount = saturate(fog_influence * override2ColorScale + override2ColorBias);
        float override2InfluenceAmount = saturate(fog_influence * override2InfluenceScale + override2InfluenceBias);
     
        float4 paramsFogOverride2;
        paramsFogOverride2.rgb = lerp(curr_col_fog, override2Color, override2ColorAmount); // r3.xyz 
               
        float ov_param1 = lerp(1.0, override2Influence, override2InfluenceAmount); // r0.z
        paramsFogOverride2.w = saturate(fog_influence * ov_param1); // r3.w

        paramsFogOverride = lerp(paramsFogOverride, paramsFogOverride2, extraFogOverride);

    }
    ret.paramsFog = paramsFogOverride;

    [branch]
    if (enable_mie_fog && !isSky)
    {
        // Stage 1: Dual-Lobe Henyey-Greenstein Mie Scattering + Optional E3 2014 Crookback Two-Tone Split
        // e3_fog_color_split = 0.0 -> 100% lighting mod .env colors
        // e3_fog_color_split > 0.0 -> smoky warm amber-brown toward sun + muted slate blue-green opposite sun (luminance locked to .env!)
        float g_tight = clamp(mie_fog_anisotropy, 0.15f, 0.90f);
        float g_broad = g_tight * 0.48f;
        float cos_theta = clamp(dot_fragDirSunDir, -1.0f, 1.0f);

        float hg1 = (1.0f - g_tight * g_tight) / (4.0f * PI * pow(max(1.0f + g_tight * g_tight - 2.0f * g_tight * cos_theta, 0.002f), 1.5f));
        float hg1_max = (1.0f - g_tight * g_tight) / (4.0f * PI * pow(max(1.0f - g_tight, 0.05f), 3.0f));
        float tight_lobe = saturate(pow(saturate(hg1 / max(hg1_max, 1e-4f)), 0.70f));

        float hg2 = (1.0f - g_broad * g_broad) / (4.0f * PI * pow(max(1.0f + g_broad * g_broad - 2.0f * g_broad * cos_theta, 0.002f), 1.5f));
        float hg2_max = (1.0f - g_broad * g_broad) / (4.0f * PI * pow(max(1.0f - g_broad, 0.08f), 3.0f));
        float broad_lobe = saturate(hg2 / max(hg2_max, 1e-4f));

        float forward_mie = saturate(tight_lobe * 0.65f + broad_lobe * 0.45f);
        float sun_day_factor = saturate(GlobalLightDirection.z * 4.5f + 0.15f);
        float dist_factor = smoothstep(14.0f, 140.0f, frag_dist);
        float dir_mix = saturate(forward_mie * 0.85f + (cos_theta * 0.5f + 0.5f) * 0.30f);

        // Lighting mod's own .env directional fog
        float3 env_two_tone = lerp(fogColorBack.rgb, fogColorFront.rgb, dir_mix);

        // E3 2014 Crookback Bog moody two-tone palette (smoky amber-brown sunward / muted slate blue-green opposite),
        // strictly luminance-matched to the lighting mod's live .env fog brightness!
        float env_luma = max(Luminance(ret.paramsFog.rgb), max(Luminance(env_two_tone), 0.05f));
        float3 e3_amber_brown = float3(0.95f, 0.68f, 0.42f) * (env_luma * 1.18f);
        float3 e3_blue_green  = float3(0.46f, 0.64f, 0.58f) * (env_luma * 1.05f);
        float3 e3_two_tone = lerp(e3_blue_green, e3_amber_brown, dir_mix);

        float3 target_fog = lerp(env_two_tone, e3_two_tone, saturate(e3_fog_color_split));
        float mie_blend = saturate(mie_fog_intensity * lerp(0.42f, 0.72f, saturate(e3_fog_color_split))) * dist_factor * sun_day_factor;
        ret.paramsFog.rgb = lerp(ret.paramsFog.rgb, target_fog, mie_blend);

        // Midground forest depth separation haze (foreground stays dark & sharp; midground trees step into atmospheric layers!)
        if (e3_fog_color_split > 0.01f)
        {
            float midground_layer = smoothstep(16.0f, 88.0f, frag_dist) * (1.0f - smoothstep(180.0f, 420.0f, frag_dist));
            float depth_boost = midground_layer * saturate(e3_fog_color_split) * mie_fog_intensity * 0.16f * sun_day_factor;
            ret.paramsFog.w = saturate(ret.paramsFog.w + depth_boost * (1.0f - ret.paramsFog.w));
        }

        // Subtle physical sunward Mie forward-scatter glow
        float sun_halo = tight_lobe * dist_factor * sun_day_factor * mie_fog_intensity * 0.30f;
        float3 halo_col = lerp(fogColorFront.rgb, e3_amber_brown, saturate(e3_fog_color_split * 0.75f));
        ret.paramsFog.rgb += halo_col * sun_halo;
    }

    // Physical Atmospheric Aerial Perspective (100% Lighting-Mod .env Palette — Altitude & Depth Realism Only!)
    [branch]
    if (enable_aerial_perspective && !isSky && aerial_perspective_strength > 0.005f && frag_dist > 50.0f)
    {
        float cos_t = clamp(dot_fragDirSunDir, -1.0f, 1.0f);
        float sun_elev = saturate(GlobalLightDirection.z * 4.5f + 0.15f);

        // Altitude-dependent exponential atmosphere density (crisp higher mountain peaks, denser deep valleys)
        float alt_avg = max(0.5f * (camPos.z + fragPosWorldSpace.z), -20.0f);
        float h_scale = lerp(1.0f, exp(-max(alt_avg, 0.0f) * (0.0035f * aerial_height_falloff)), 0.68f);

        float rayleigh_phase = 0.75f * (1.0f + cos_t * cos_t);
        float dist_km = max(frag_dist - 50.0f, 0.0f) * 0.001f;
        float opt_depth = dist_km * 0.40f * h_scale * aerial_perspective_strength;
        float scatter_amt = (1.0f - exp(-opt_depth * max(aerial_rayleigh_strength, 0.2f))) * smoothstep(50.0f, 220.0f, frag_dist);

        // Pull 100% of distant mountain color from lighting mod's OWN .env aerial/sky horizon colors!
        float3 env_aerial = lerp(aerialColorBack.rgb, aerialColorFront.rgb, saturate(cos_t * 0.5f + 0.5f));
        float3 env_horizon = lerp(env_aerial, skyColorHorizon.rgb, 0.30f);
        float3 ap_color = env_horizon * lerp(0.88f, 1.08f, rayleigh_phase * 0.5f) * lerp(0.45f, 1.0f, sun_elev);

        ret.paramsAerial.rgb = lerp(ret.paramsAerial.rgb, ap_color, scatter_amt * 0.45f);
        ret.paramsAerial.w = saturate(ret.paramsAerial.w + scatter_amt * 0.26f * (1.0f - ret.paramsFog.w));
    }

    // World-Space Low Valley & Swamp Height Fog + 3D Drifting Noise (100% Lighting-Mod .env Color!)
    [branch]
    if (enable_valley_fog && !isSky && valley_fog_density > 0.005f && frag_dist > 14.0f)
    {
        float sun_z = GlobalLightDirection.z;
        float twilight_boost = 0.45f + 0.75f * (1.0f - smoothstep(0.05f, 0.38f, sun_z));

        float base_alt = min(camPos.z, 5.0f) + valley_fog_height_offset;
        float h_above_floor = max(fragPosWorldSpace.z - base_alt, 0.0f);
        float height_mask = exp(-h_above_floor * 0.14f);

        float3 vp = fragPosWorldSpace * 0.045f + float3(game_time * 0.020f, game_time * 0.011f, -game_time * 0.003f);
        float mist_n0 = sin(vp.x + cos(vp.y * 0.79f + vp.z * 0.61f));
        float mist_n1 = cos(vp.y * 1.27f - sin(vp.x * 0.71f - vp.z * 0.83f));
        float mist_pattern = saturate(0.62f + 0.38f * (mist_n0 * mist_n1));

        float dist_factor = smoothstep(14.0f, 110.0f, frag_dist) * (1.0f - smoothstep(260.0f, 650.0f, frag_dist));
        float valley_amt = saturate(height_mask * mist_pattern * dist_factor * twilight_boost * valley_fog_density * 0.32f);

        float3 mist_col = lerp(fogColorMiddle.rgb, fogColorBack.rgb, 0.45f);
        float sun_scatter = pow(saturate(dot_fragDirSunDir * 0.5f + 0.5f), 4.0f) * saturate(sun_z * 4.0f);
        mist_col = lerp(mist_col, fogColorFront.rgb, sun_scatter * 0.40f);

        ret.paramsFog.rgb = lerp(ret.paramsFog.rgb, mist_col, valley_amt * 0.75f);
        ret.paramsFog.w = saturate(ret.paramsFog.w + valley_amt * (1.0f - ret.paramsFog.w));
    }

    return ret;
}

// Exact fog transmittance and additive inscatter at a world position for post-fog passes
// (SSILVB / LocalPCSS / HiZSSR) so AO & local shadows never darken fog inscatter!
void ComputeSceneFogExact(float3 world_pos, out float fog_transmittance, out float3 fog_inscatter)
{
    FogResult f = CalculateFog(world_pos, 1.0f, false);
    float t_aerial = saturate(1.0f - f.paramsAerial.w);
    float t_fog = saturate(1.0f - f.paramsFog.w);
    fog_transmittance = t_aerial * t_fog;
    // Exact additive fog inscatter already baked into hdr_col by FogPS
    fog_inscatter = max(f.paramsFog.rgb, 0.0f) * saturate(f.paramsFog.w);
}

// Fast analytic fog transmittance estimate for post-fog passes (SSILVB / LocalPCSS / HiZSSR)
// so AO, local shadows & reflections fade smoothly behind fog instead of drawing ON TOP of fog!
float EstimateSceneFogTransmittance(float scene_depth)
{
    if (scene_depth <= aerialParams.y)
    {
        return 1.0f;
    }
    float dist = min(max(0.0f, scene_depth - near_plane), fogBaseParams.z);
    float density = max(fogDensityParamsScene.x, 0.0f);
    float fog_raw = 1.0f - exp(-dist * density * 0.90f);
    float fog_scale = saturate((dist - aerialParams.y) * aerialParams.z);
    float fog_amt = saturate(fog_scale * pow(max(fog_raw, 1e-5f), max(fogBaseParams.w, 0.25f)));
    if (enable_mie_fog && e3_fog_color_split > 0.01f)
    {
        float mid_layer = smoothstep(16.0f, 88.0f, dist) * (1.0f - smoothstep(180.0f, 420.0f, dist));
        fog_amt = saturate(fog_amt + mid_layer * saturate(e3_fog_color_split) * mie_fog_intensity * 0.16f * (1.0f - fog_amt));
    }
    return saturate(1.0f - fog_amt);
}


float3 ApplyFog(float3 color, FogResult fog)
{
    const float3 LuminanceFactors = float3(0.333f, 0.555f, 0.222f);

    float3 aerialColor = dot(LuminanceFactors, color) * fog.paramsAerial.xyz;
    color = lerp(color, aerialColor, fog.paramsAerial.w);
    color = lerp(color, fog.paramsFog.xyz, fog.paramsFog.w);
    return color.xyz;
}

#endif