#pragma once
#include "shader_types.h"

#include <unordered_map>
#include <string>
#include <typeinfo>

#include "windows.h"

namespace w3
{

enum CONFIG_MODE : int
{
    CONFIG_MODE_ENV = 0,
    CONFIG_MODE_GLOBAL = 1,
};

enum ANTI_ALIASING_METHOD : int
{
    ANTI_ALIASING_METHOD_VANILLA = 0,
    ANTI_ALIASING_METHOD_VANILLA_PLUS = 1,
    ANTI_ALIASING_METHOD_TAA = 2,
    ANTI_ALIASING_METHOD_DLAA = 3,
};

enum TONEMAP_MODE : int
{
    TONEMAP_MODE_VANILLA = 0,
    TONEMAP_MODE_BLITZFX = 1,
    TONEMAP_MODE_AGX = 2,
    TONEMAP_MODE_GT = 3,
    TONEMAP_MODE_KHRONOS_PBR_NEUTRAL = 4,
};

enum DLAA_PRESET : int
{
    DLAA_PRESET_DEFAULT = 0,
    DLAA_PRESET_J = 1,
    DLAA_PRESET_K = 2,
    DLAA_PRESET_L = 3,
    DLAA_PRESET_M = 4,
};

enum REFLEX_MODE : int
{
    REFLEX_MODE_OFF = 0,
    REFLEX_MODE_ON = 1,
    REFLEX_MODE_ON_BOOST = 2,
};

enum DEPTH_OF_FIELD_BLUR_TYPE : int
{
    DEPTH_OF_FIELD_BLUR_TYPE_VANILLA = 0,
    DEPTH_OF_FIELD_BLUR_TYPE_BOKEH = 1,
};

struct Configuration
{
    int v_sync_interval = 0;

    int toggle_blitz_fx_key = VK_F7;
    int open_settings_key = VK_F8;

    bool enable_soft_shadows = true;
    bool enable_contact_shadows = true;

    bool enable_motion_blur = true;
    float bloom_scattering = 0.055f;
    float hdr_saturation = 0.96f;
    float hdr_contrast = 1.0f;
    bool physical_ao = true;
    bool enable_tonemap = true;
    bool physical_sun = true;
    float exposure_scale = 1.0f;
    bool enable_hdr_color_filter = false;
    float3 hdr_color_filter {1.0f, 1.0f, 1.0f};

    bool enable_custom_sun_radius = true;
    float sun_radius = 0.7f;

    bool unify_player_light_influence = true;
    float player_light_scale = 0.5f;

    bool disable_parametric_balance = false;

    float cinematic_border_gameplay = 0.0f;
    float cinematic_border_cutscene = 0.0f;

    int debug_view_mode = 0;

    float vignette_intensity = 0.35f;
    float vignette_exponent = 2.0f;
    float vignette_start_offset = 0.2f;

    bool enable_water = true;
    int water_config_mode = CONFIG_MODE_ENV;
    float3 underwater_fog_color{ 0.0f, 0.16f, 0.22f };
    float underwater_fog_density = 0.05f;
    float underwater_fog_diffusion = 0.7f;
    float underwater_fog_anisotropy = 0.1f;
    float underwater_fog_color_max_luma = 0.1f;
    float underwater_fog_density_scale = 0.1f;
    float water_depth_scale = 2.0f;

    bool enable_aurora = false;
    float aurora_brightness = 64.0f;
    float3 aurora_color_bottom = { 0.0f, 1.0f, 0.3f };
    float3 aurora_color_top = { 0.0f, 0.13f, 0.65f };

    int hairworks_shadow_quality = 2;

    bool enable_refractive_raindrops = true;
    bool enable_pbr_lighting = true;

    int anti_aliasing_method = ANTI_ALIASING_METHOD_TAA;
    float taa_resolve_filter_width = 2.0f;
    float taa_history_sharpening = 0.7f;
    float taa_sharpening = 0.9f;

    int gameplay_dof_config_mode = CONFIG_MODE_GLOBAL;
    int gameplay_dof_blur_type = DEPTH_OF_FIELD_BLUR_TYPE_BOKEH;
    float gameplay_dof_intensity_scale = 1.0f;
    float gameplay_dof_intensity = 0.22f;
    float gameplay_dof_focus_distance = 45.0f;
    float gameplay_dof_blur_distance = 180.0f;

    // --- Custom Graphics Upgrade Switches ---
    // DLAA Preset (0=Default, 1=J, 2=K Transformer [Best for DLAA 1:1], 3=L UltraPerf, 4=M Perf)
    int dlaa_preset = DLAA_PRESET_K;

    // NVIDIA Reflex
    int reflex_mode = REFLEX_MODE_ON;
    int reflex_fps_limit = 0;

    // Tonemapping switch (0=Vanilla, 1=BlitzFX, 2=AgX, 3=GT, 4=Khronos PBR Neutral)
    int tonemap_mode = TONEMAP_MODE_BLITZFX;

    // Cinematic DoF (Witcher 2 HDR Bokeh profile + gentle Dialogue auto-focus profile)
    bool enable_w2_cinematic_dof = true;
    float w2_dof_bokeh_boost = 1.25f;
    float w2_dof_creamy_strength = 0.90f;
    bool enable_w2_dialogue_dof = true;
    float w2_dialogue_dof_intensity = 0.42f;
    float w2_dialogue_min_focus_distance = 1.60f;

    // SSILVB (Screen-Space Indirect Lighting with Visibility Bitmasks: VBAO + Multi-Bounce VBGI + SVGF)
    bool enable_ssilvb = true;
    float ssilvb_gi_intensity = 0.85f;
    float ssilvb_ao_strength = 0.55f;
    float ssilvb_multi_bounce = 0.65f;
    float ssilvb_radius = 1.5f;
    int ssilvb_debug_view = 0;

    // Volumetric Fog & Tree God-Rays (Shadow-Map Raymarched + Temporal)
    bool enable_volumetric_fog = true;
    float volumetric_fog_intensity = 0.38f;
    float volumetric_fog_anisotropy = 0.72f;
    float volumetric_fog_height_falloff = 0.045f;
    float volumetric_fog_local_lights = 0.45f;

    // Haircards Anisotropic Sheen/AO & Foliage Micro-Sheen
    bool enable_haircard_upgrade = true;
    float haircard_shine_strength = 0.45f;
    float haircard_ao_strength = 0.40f;
    bool enable_foliage_micro_sheen = true;

    // Hi-Z Screen-Space Reflections (SSR)
    bool enable_hiz_ssr = true;
    float hiz_ssr_intensity = 0.85f;
    float hiz_ssr_max_roughness = 0.58f;
    float hiz_ssr_thickness = 0.35f;

    // Dynamic Rain Wetness & Procedural Puddle Ripples
    bool enable_rain_wetness = true;
    float rain_wetness_strength = 0.85f;
    float rain_puddle_coverage = 0.55f;
    float rain_ripple_intensity = 0.80f;
    float rain_wetness_override = 0.0f;

    // PCSS Contact-Hardening Soft Shadows for Local Lights (Torches / Campfires / Candles)
    bool enable_local_pcss = true;
    float local_pcss_strength = 0.50f;
    float local_pcss_softness = 0.65f;

    // Physical Atmospheric Aerial Perspective (Rayleigh + Mie Altitude Scattering)
    bool enable_aerial_perspective = true;
    float aerial_perspective_strength = 0.65f;
    float aerial_rayleigh_strength = 0.80f;
    float aerial_height_falloff = 0.50f;

    // Auto-Exposure (Histogram Eye Adaptation), Local Tonemapping & Purkinje Night Vision
    bool enable_auto_exposure = true;
    float auto_exposure_speed_up = 2.0f;
    float auto_exposure_speed_down = 0.65f;
    bool enable_local_tonemapping = true;
    float local_tonemap_shadows = 0.08f;
    float local_tonemap_highlights = 0.15f;
    bool enable_purkinje = true;
    float purkinje_strength = 0.55f;

    // Debanding, Heat Haze, E3 Fiery Witcher Senses & Long-Range Screen-Space Shadows
    bool enable_debanding = true;
    bool enable_heat_haze = true;
    float heat_haze_strength = 0.65f;
    bool enable_e3_senses_fire = true;
    float e3_senses_fire_strength = 0.80f;
    bool enable_long_range_sss = true;

    // Advanced PBR Lighting: Micro-Shadowing, Multi-Scatter GGX, Bent Hemi Ambient, Night Rim, Snow Glints, Rain Streaks
    bool enable_micro_shadowing = true;
    float micro_shadow_strength = 0.75f;
    bool enable_multiscatter_ggx = true;
    bool enable_bent_hemi_ambient = true;
    float bent_hemi_strength = 0.65f;
    bool enable_night_rim = true;
    float night_rim_strength = 0.55f;
    bool enable_snow_glints = true;
    float snow_glint_strength = 0.75f;
    bool enable_rain_streaks = true;
    float rain_streak_strength = 0.75f;

    // World-Space Valley/Swamp Fog, Physical Sky (Rayleigh+Mie), Shallow Water Absorption & E3 Jimenez Bloom
    bool enable_valley_fog = true;
    float valley_fog_density = 0.55f;
    float valley_fog_height_offset = 0.0f;
    bool enable_physical_sky = true;
    float physical_sky_strength = 0.55f;
    bool enable_shallow_water_abs = true;
    float shallow_water_abs_strength = 0.75f;
    bool enable_e3_bloom_shaping = true;
    float e3_bloom_threshold = 1.35f;
    float e3_bloom_knee = 0.45f;
    float e3_fog_color_split = 0.62f;

    // Bent Normals + Specular Occlusion
    bool enable_bent_normals_so = true;
    float bent_normal_strength = 0.65f;
    float specular_occlusion_strength = 0.85f;

    // Stage 1: Atmosphere & Sharpness
    bool enable_mie_fog = true;
    float mie_fog_anisotropy = 0.68f;
    float mie_fog_intensity = 0.85f;
    float3 mie_fog_warm_color = { 1.0f, 0.78f, 0.50f };
    float3 mie_fog_cool_color = { 0.48f, 0.64f, 0.85f };

    bool enable_cloud_shadows = true;
    float cloud_shadow_intensity = 0.42f;
    float cloud_shadow_scale = 1.0f;
    float cloud_shadow_speed = 1.0f;

    bool enable_cas = true;
    float cas_sharpening = 0.60f;

    // Stage 2: E3 Materials & Skin
    bool enable_e3_glossy_ground = true;
    float e3_ground_roughness_scale = 0.68f;
    float e3_ground_fresnel_boost = 0.55f;
    float e3_ground_bloom_boost = 0.22f;

    bool enable_foliage_translucency = true;
    float foliage_translucency_strength = 1.25f;

    bool enable_roach_satin_coat = true;
    float roach_satin_strength = 0.75f;

    bool enable_sssss = true;
    float sssss_strength = 0.55f;
    float sssss_radius = 0.75f;

    static std::unordered_map<std::string, std::string> ToMap(const Configuration& config);
    static Configuration FromMap(const std::unordered_map<std::string, std::string>& map);

private:
    struct VariableInfo
    {
        uint64_t address_offset;
        const std::type_info* type_info;
    };
    static const std::unordered_map<std::string, VariableInfo> name_to_variable_map;
    static std::unordered_map<std::string, VariableInfo> CreateNameToVariableMap();
};
}
