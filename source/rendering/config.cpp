#include "config.h"

using namespace w3;

#define EMPLACE_VARIABLE(variable, name) \
    { \
        auto base = reinterpret_cast<uint64_t>(&config); \
        uint64_t offset = reinterpret_cast<uint64_t>(&(variable)) - base; \
        map[name] = VariableInfo{offset, &typeid(variable)}; \
    }

std::unordered_map<std::string, Configuration::VariableInfo> Configuration::CreateNameToVariableMap()
{
    Configuration config;
    std::unordered_map<std::string, VariableInfo> map;

    EMPLACE_VARIABLE(config.toggle_blitz_fx_key, "ToggleBlitzFXKey")
    EMPLACE_VARIABLE(config.open_settings_key, "OpenSettingsKey")

    EMPLACE_VARIABLE(config.v_sync_interval, "ForceVSyncInterval")
    EMPLACE_VARIABLE(config.enable_motion_blur, "MotionBlur")
    EMPLACE_VARIABLE(config.bloom_scattering, "BloomScattering")
    EMPLACE_VARIABLE(config.physical_ao, "PhysicalAO")
    EMPLACE_VARIABLE(config.enable_tonemap, "Tonemap")
    EMPLACE_VARIABLE(config.physical_sun, "PhysicalSun")
    EMPLACE_VARIABLE(config.enable_custom_sun_radius, "EnableCustomSunRadius")
    EMPLACE_VARIABLE(config.sun_radius, "SunRadius")
    EMPLACE_VARIABLE(config.exposure_scale, "ExposureScale")
    EMPLACE_VARIABLE(config.hdr_saturation, "HDRSaturation")
    EMPLACE_VARIABLE(config.hdr_contrast, "HDRContrast")
    EMPLACE_VARIABLE(config.enable_hdr_color_filter, "EnableHDRColorFilter")
    EMPLACE_VARIABLE(config.hdr_color_filter, "HDRColorFilter")
    EMPLACE_VARIABLE(config.unify_player_light_influence, "UnifyPlayerLightInfluence")
    EMPLACE_VARIABLE(config.player_light_scale, "PlayerLightScale")
    EMPLACE_VARIABLE(config.disable_parametric_balance, "DisableParametricBalance")
    EMPLACE_VARIABLE(config.cinematic_border_gameplay, "CinematicBorderGameplay")
    EMPLACE_VARIABLE(config.cinematic_border_cutscene, "CinematicBorderCutscene")
    EMPLACE_VARIABLE(config.vignette_intensity, "VignetteIntensity")
    EMPLACE_VARIABLE(config.vignette_exponent, "VignetteExponent")
    EMPLACE_VARIABLE(config.vignette_start_offset, "VignetteStartOffset")
    EMPLACE_VARIABLE(config.enable_water, "EnableWater")
    EMPLACE_VARIABLE(config.underwater_fog_diffusion, "UnderwaterFogDiffusion")
    EMPLACE_VARIABLE(config.hairworks_shadow_quality, "HairworksShadowQuality")
    EMPLACE_VARIABLE(config.water_config_mode, "WaterConfigMode")
    EMPLACE_VARIABLE(config.underwater_fog_color, "UnderwaterFogColor")
    EMPLACE_VARIABLE(config.underwater_fog_density, "UnderwaterFogDensity")
    EMPLACE_VARIABLE(config.underwater_fog_anisotropy, "UnderwaterFogAnisotropy")
    EMPLACE_VARIABLE(config.underwater_fog_color_max_luma, "UnderwaterFogColorMaxLuma")
    EMPLACE_VARIABLE(config.underwater_fog_density_scale, "UnderwaterFogDensityScale")
    EMPLACE_VARIABLE(config.water_depth_scale, "WaterDepthScale")
    EMPLACE_VARIABLE(config.enable_refractive_raindrops, "EnableRefractiveRaindrops")
    EMPLACE_VARIABLE(config.anti_aliasing_method, "AntiAliasingMethod")
    EMPLACE_VARIABLE(config.taa_sharpening, "TAASharpening")
    EMPLACE_VARIABLE(config.taa_history_sharpening, "TAAHistorySharpening")
    EMPLACE_VARIABLE(config.taa_resolve_filter_width, "TAAResolveFilterWidth")
    EMPLACE_VARIABLE(config.enable_aurora, "EnableAurora")
    EMPLACE_VARIABLE(config.enable_pbr_lighting, "EnablePBRLighting")
    EMPLACE_VARIABLE(config.aurora_brightness, "AuroraBrightness")
    EMPLACE_VARIABLE(config.aurora_color_bottom, "AuroraColorBottom")
    EMPLACE_VARIABLE(config.aurora_color_top, "AuroraColorTop")
    EMPLACE_VARIABLE(config.enable_soft_shadows, "EnableSoftShadows")
    EMPLACE_VARIABLE(config.enable_contact_shadows, "EnableContactShadows")
    EMPLACE_VARIABLE(config.gameplay_dof_config_mode, "GameplayDofConfigMode")
    EMPLACE_VARIABLE(config.gameplay_dof_blur_type, "GameplayDofBlurType")
    EMPLACE_VARIABLE(config.gameplay_dof_intensity_scale, "GameplayDofIntensityScale")
    EMPLACE_VARIABLE(config.gameplay_dof_intensity, "GameplayDofIntensity")
    EMPLACE_VARIABLE(config.gameplay_dof_focus_distance, "GameplayDofFocusDistance")
    EMPLACE_VARIABLE(config.gameplay_dof_blur_distance, "GameplayDofBlurDistance")

    // Custom Graphics Upgrade Switches
    EMPLACE_VARIABLE(config.dlaa_preset, "DlaaPreset")
    EMPLACE_VARIABLE(config.reflex_mode, "NvidiaReflexMode")
    EMPLACE_VARIABLE(config.reflex_fps_limit, "NvidiaReflexFpsLimit")
    EMPLACE_VARIABLE(config.tonemap_mode, "TonemapMode")

    EMPLACE_VARIABLE(config.enable_w2_cinematic_dof, "EnableW2CinematicDof")
    EMPLACE_VARIABLE(config.w2_dof_bokeh_boost, "W2DofBokehBoost")
    EMPLACE_VARIABLE(config.w2_dof_creamy_strength, "W2DofCreamyStrength")
    EMPLACE_VARIABLE(config.enable_w2_dialogue_dof, "EnableW2DialogueDof")
    EMPLACE_VARIABLE(config.w2_dialogue_dof_intensity, "W2DialogueDofIntensity")
    EMPLACE_VARIABLE(config.w2_dialogue_min_focus_distance, "W2DialogueMinFocusDistance")

    EMPLACE_VARIABLE(config.enable_ssilvb, "EnableSSILVB")
    EMPLACE_VARIABLE(config.ssilvb_gi_intensity, "SSILVBGIIntensity")
    EMPLACE_VARIABLE(config.ssilvb_ao_strength, "SSILVBAOStrength")
    EMPLACE_VARIABLE(config.ssilvb_multi_bounce, "SSILVBMultiBounce")
    EMPLACE_VARIABLE(config.ssilvb_radius, "SSILVBRadius")
    EMPLACE_VARIABLE(config.ssilvb_debug_view, "SSILVBDebugView")

    EMPLACE_VARIABLE(config.enable_volumetric_fog, "EnableVolumetricFog")
    EMPLACE_VARIABLE(config.volumetric_fog_intensity, "VolumetricFogIntensity")
    EMPLACE_VARIABLE(config.volumetric_fog_anisotropy, "VolumetricFogAnisotropy")
    EMPLACE_VARIABLE(config.volumetric_fog_height_falloff, "VolumetricFogHeightFalloff")
    EMPLACE_VARIABLE(config.volumetric_fog_local_lights, "VolumetricFogLocalLights")

    EMPLACE_VARIABLE(config.enable_haircard_upgrade, "EnableHaircardUpgrade")
    EMPLACE_VARIABLE(config.haircard_shine_strength, "HaircardShineStrength")
    EMPLACE_VARIABLE(config.haircard_ao_strength, "HaircardAOStrength")
    EMPLACE_VARIABLE(config.enable_foliage_micro_sheen, "EnableFoliageMicroSheen")

    EMPLACE_VARIABLE(config.enable_hiz_ssr, "EnableHiZSSR")
    EMPLACE_VARIABLE(config.hiz_ssr_intensity, "HiZSSRIntensity")
    EMPLACE_VARIABLE(config.hiz_ssr_max_roughness, "HiZSSRMaxRoughness")
    EMPLACE_VARIABLE(config.hiz_ssr_thickness, "HiZSSRThickness")

    EMPLACE_VARIABLE(config.enable_rain_wetness, "EnableRainWetness")
    EMPLACE_VARIABLE(config.rain_wetness_strength, "RainWetnessStrength")
    EMPLACE_VARIABLE(config.rain_puddle_coverage, "RainPuddleCoverage")
    EMPLACE_VARIABLE(config.rain_ripple_intensity, "RainRippleIntensity")
    EMPLACE_VARIABLE(config.rain_wetness_override, "RainWetnessOverride")

    EMPLACE_VARIABLE(config.enable_local_pcss, "EnableLocalPCSS")
    EMPLACE_VARIABLE(config.local_pcss_strength, "LocalPCSSStrength")
    EMPLACE_VARIABLE(config.local_pcss_softness, "LocalPCSSSoftness")

    EMPLACE_VARIABLE(config.enable_aerial_perspective, "EnableAerialPerspective")
    EMPLACE_VARIABLE(config.aerial_perspective_strength, "AerialPerspectiveStrength")
    EMPLACE_VARIABLE(config.aerial_rayleigh_strength, "AerialRayleighStrength")
    EMPLACE_VARIABLE(config.aerial_height_falloff, "AerialHeightFalloff")

    EMPLACE_VARIABLE(config.enable_auto_exposure, "EnableAutoExposure")
    EMPLACE_VARIABLE(config.auto_exposure_speed_up, "AutoExposureSpeedUp")
    EMPLACE_VARIABLE(config.auto_exposure_speed_down, "AutoExposureSpeedDown")
    EMPLACE_VARIABLE(config.enable_local_tonemapping, "EnableLocalTonemapping")
    EMPLACE_VARIABLE(config.local_tonemap_shadows, "LocalTonemapShadows")
    EMPLACE_VARIABLE(config.local_tonemap_highlights, "LocalTonemapHighlights")
    EMPLACE_VARIABLE(config.enable_purkinje, "EnablePurkinje")
    EMPLACE_VARIABLE(config.purkinje_strength, "PurkinjeStrength")

    EMPLACE_VARIABLE(config.enable_debanding, "EnableDebanding")
    EMPLACE_VARIABLE(config.enable_heat_haze, "EnableHeatHaze")
    EMPLACE_VARIABLE(config.heat_haze_strength, "HeatHazeStrength")
    EMPLACE_VARIABLE(config.enable_e3_senses_fire, "EnableE3SensesFire")
    EMPLACE_VARIABLE(config.e3_senses_fire_strength, "E3SensesFireStrength")
    EMPLACE_VARIABLE(config.enable_long_range_sss, "EnableLongRangeSSS")

    EMPLACE_VARIABLE(config.enable_micro_shadowing, "EnableMicroShadowing")
    EMPLACE_VARIABLE(config.micro_shadow_strength, "MicroShadowStrength")
    EMPLACE_VARIABLE(config.enable_multiscatter_ggx, "EnableMultiScatterGGX")
    EMPLACE_VARIABLE(config.enable_bent_hemi_ambient, "EnableBentHemiAmbient")
    EMPLACE_VARIABLE(config.bent_hemi_strength, "BentHemiStrength")
    EMPLACE_VARIABLE(config.enable_night_rim, "EnableNightRim")
    EMPLACE_VARIABLE(config.night_rim_strength, "NightRimStrength")
    EMPLACE_VARIABLE(config.enable_snow_glints, "EnableSnowGlints")
    EMPLACE_VARIABLE(config.snow_glint_strength, "SnowGlintStrength")
    EMPLACE_VARIABLE(config.enable_rain_streaks, "EnableRainStreaks")
    EMPLACE_VARIABLE(config.rain_streak_strength, "RainStreakStrength")

    EMPLACE_VARIABLE(config.enable_valley_fog, "EnableValleyFog")
    EMPLACE_VARIABLE(config.valley_fog_density, "ValleyFogDensity")
    EMPLACE_VARIABLE(config.valley_fog_height_offset, "ValleyFogHeightOffset")
    EMPLACE_VARIABLE(config.enable_physical_sky, "EnablePhysicalSky")
    EMPLACE_VARIABLE(config.physical_sky_strength, "PhysicalSkyStrength")
    EMPLACE_VARIABLE(config.enable_shallow_water_abs, "EnableShallowWaterAbs")
    EMPLACE_VARIABLE(config.shallow_water_abs_strength, "ShallowWaterAbsStrength")
    EMPLACE_VARIABLE(config.enable_e3_bloom_shaping, "EnableE3BloomShaping")
    EMPLACE_VARIABLE(config.e3_bloom_threshold, "E3BloomThreshold")
    EMPLACE_VARIABLE(config.e3_bloom_knee, "E3BloomKnee")
    EMPLACE_VARIABLE(config.e3_fog_color_split, "E3FogColorSplit")

    EMPLACE_VARIABLE(config.enable_bent_normals_so, "EnableBentNormalsSO")
    EMPLACE_VARIABLE(config.bent_normal_strength, "BentNormalStrength")
    EMPLACE_VARIABLE(config.specular_occlusion_strength, "SpecularOcclusionStrength")

    EMPLACE_VARIABLE(config.enable_mie_fog, "EnableMieFog")
    EMPLACE_VARIABLE(config.mie_fog_anisotropy, "MieFogAnisotropy")
    EMPLACE_VARIABLE(config.mie_fog_intensity, "MieFogIntensity")
    EMPLACE_VARIABLE(config.mie_fog_warm_color, "MieFogWarmColor")
    EMPLACE_VARIABLE(config.mie_fog_cool_color, "MieFogCoolColor")

    EMPLACE_VARIABLE(config.enable_cloud_shadows, "EnableCloudShadows")
    EMPLACE_VARIABLE(config.cloud_shadow_intensity, "CloudShadowIntensity")
    EMPLACE_VARIABLE(config.cloud_shadow_scale, "CloudShadowScale")
    EMPLACE_VARIABLE(config.cloud_shadow_speed, "CloudShadowSpeed")

    EMPLACE_VARIABLE(config.enable_cas, "EnableCAS")
    EMPLACE_VARIABLE(config.cas_sharpening, "CASSharpening")

    EMPLACE_VARIABLE(config.enable_e3_glossy_ground, "EnableE3GlossyGround")
    EMPLACE_VARIABLE(config.e3_ground_roughness_scale, "E3GroundRoughnessScale")
    EMPLACE_VARIABLE(config.e3_ground_fresnel_boost, "E3GroundFresnelBoost")
    EMPLACE_VARIABLE(config.e3_ground_bloom_boost, "E3GroundBloomBoost")

    EMPLACE_VARIABLE(config.enable_foliage_translucency, "EnableFoliageTranslucency")
    EMPLACE_VARIABLE(config.foliage_translucency_strength, "FoliageTranslucencyStrength")

    EMPLACE_VARIABLE(config.enable_roach_satin_coat, "EnableRoachSatinCoat")
    EMPLACE_VARIABLE(config.roach_satin_strength, "RoachSatinStrength")

    EMPLACE_VARIABLE(config.enable_sssss, "EnableSSSSS")
    EMPLACE_VARIABLE(config.sssss_strength, "SSSSSStrength")
    EMPLACE_VARIABLE(config.sssss_radius, "SSSSSRadius")

    return map;
}
const std::unordered_map<std::string, Configuration::VariableInfo> Configuration::name_to_variable_map = CreateNameToVariableMap();


std::unordered_map<std::string, std::string> Configuration::ToMap(const Configuration& config)
{
    std::unordered_map<std::string, std::string> map;
    for (const auto& pair : name_to_variable_map)
    {
        const std::type_info& type_info = *pair.second.type_info;
        void* variable_ptr = reinterpret_cast<void*>(reinterpret_cast<uint64_t>(&config) + pair.second.address_offset);
        if (type_info == typeid(bool))
        {
            bool variable = *static_cast<bool*>(variable_ptr);
            map[pair.first] = variable ? "1" : "0";
        }
        if (type_info == typeid(int))
        {
            int variable = *static_cast<int*>(variable_ptr);
            map[pair.first] = std::to_string(variable);
        }
        else if (type_info == typeid(float))
        {
            float variable = *static_cast<float*>(variable_ptr);
            map[pair.first] = std::to_string(variable);
        }
        else if (type_info == typeid(float3))
        {
            float3 variable = *static_cast<float3*>(variable_ptr);
            map[pair.first + "R"] = std::to_string(variable.x);
            map[pair.first + "G"] = std::to_string(variable.y);
            map[pair.first + "B"] = std::to_string(variable.z);
        }
    }
    return map;
}
Configuration Configuration::FromMap(const std::unordered_map<std::string, std::string>& map)
{
    Configuration config;
    for (const auto& pair : map)
    {
        std::string variable_name = pair.first;
        const std::string& variable_value_str = pair.second;

        auto iterator = name_to_variable_map.find(variable_name);
        if (iterator == name_to_variable_map.end())
        {
            // remove last character in case the key is one of 3 RGB values
            variable_name.pop_back();
            iterator = name_to_variable_map.find(variable_name);
            if (iterator == name_to_variable_map.end())
            {
                continue;
            }
        }

        const VariableInfo& variable_info = iterator->second;
        const std::type_info& type_info = *variable_info.type_info;
        void* variable_ptr = reinterpret_cast<void*>(reinterpret_cast<uint64_t>(&config) + variable_info.address_offset);
        if (type_info == typeid(bool))
        {
            bool variable = variable_value_str != "0";
            *static_cast<bool*>(variable_ptr) = variable;
        }
        else if (type_info == typeid(int))
        {
            int variable = std::stoi(variable_value_str);
            *static_cast<int*>(variable_ptr) = variable;
        }
        else if (type_info == typeid(float))
        {
            float variable = std::stof(variable_value_str);
            *static_cast<float*>(variable_ptr) = variable;
        }
        else if (type_info == typeid(float3))
        {
            float3 variable = {};
            auto map_iterator = map.find(variable_name + "R");
            if (map_iterator != map.end())
            {
                variable.x = std::stof(map_iterator->second);
            }
            map_iterator = map.find(variable_name + "G");
            if (map_iterator != map.end())
            {
                variable.y = std::stof(map_iterator->second);
            }
            map_iterator = map.find(variable_name + "B");
            if (map_iterator != map.end())
            {
                variable.z = std::stof(map_iterator->second);
            }
            *static_cast<float3*>(variable_ptr) = variable;
        }
    }
    return config;
}
