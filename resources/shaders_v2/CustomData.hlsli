#ifndef CUSTOM_FRAME_DATA_HLSLI
#define CUSTOM_FRAME_DATA_HLSLI
#include "Common.hlsli"
#include "GameData.hlsli"

struct FrustumVolumeParams
{
    float3 resolution;
    float3 resolution_reciprocal;
    float range;
    float4 depth_distribution_params;
};

cbuffer _CustomFrameData
{
    uint frame_counter;
    float frame_time_seconds;

    float cascade_shadow_map_depth_scale;
    float cascade_penumbra_scale;

	// near plane for these matrices is hardcoded to 0.2
    row_major float4x4 frustum_volume_view_projection_matrix;
    row_major float4x4 frustum_volume_previous_view_projection_matrix;
    row_major float4x4 frustum_volume_projection_matrix;
    row_major float4x4 frustum_volume_inverse_view_projection_matrix;

    FrustumVolumeParams water_depth_volume_params;
    
    row_major float4x4 view_projection_matrix;
    row_major float4x4 inverse_view_projection_matrix;
    row_major float4x4 history_view_projection_matrix;
    row_major float4x4 history_view_projection_matrix_2;

    float2 taa_jitter;
    float depth_similarity_sigma;
	float num_clipmap_levels;
	
    float terrain_size;
    float ambient_transmittance_attenuation;
    float sun_outer_space_luminance;
    float game_time;
	
    struct AtmosphereParams
    {
        float3 rayleigh_scattering;
        float mie_scattering;
        float3 absorbtion;
        float mie_absorbtion_scale;
	
        float rayleigh_scale_height;
        float mie_scale_height;
    } atmosphere_params;

    float3 hdr_color_filter;
    float hdr_saturation;

    float bloom_scattering;
    bool modify_tonemap;
    float exposure_scale;
    bool enable_custom_sun_radius;

    float custom_sun_radius;
    bool enable_parametric_color_balance;
    float cinematic_border;
    int debug_view_mode;

    float hdr_contrast;
    float vignette_intensity;
    float vignette_exponent;
    float vignette_start_offset;

    float sharpening;
    bool is_camera_cut;
    float underwater_fog_diffusion_scale;
    int hairworks_shadow_sample_count;

    float3 water_refracted_directional_light_direction;
    float water_refracted_directional_light_fraction;

    float3 water_scattering_coefficient;
    float underwater_fog_anisotropy;

    float3 water_absorbtion_coefficient;
    float water_depth_scale;

    float taa_history_sharpening;
    float taa_resolve_quincunx_weight;
    float taa_resolve_outer_weight;
    bool enable_soft_shadows;

    float3 aurora_color_bottom;
    float aurora_brightness;
    float3 aurora_color_top;
    float gameplay_dof_intensity;

    float gameplay_dof_focus_distance;
    float gameplay_dof_blur_distance;
    bool enable_custom_gameplay_dof_params;
    float gameplay_dof_intensity_scale;

    bool enable_pbr_lighting;
    int tonemap_mode;
    bool is_cutscene;
    bool has_underwater_fog_mask;

    bool enable_w2_cinematic_dof;
    float w2_dof_bokeh_boost;
    float w2_dof_creamy_strength;
    bool enable_w2_dialogue_dof;

    float w2_dialogue_dof_intensity;
    bool enable_bent_normals_so;
    float bent_normal_strength;
    float specular_occlusion_strength;

    bool enable_mie_fog;
    float mie_fog_anisotropy;
    float mie_fog_intensity;
    bool enable_cloud_shadows;

    float3 mie_fog_warm_color;
    float cloud_shadow_intensity;

    float3 mie_fog_cool_color;
    float cloud_shadow_scale;

    float cloud_shadow_speed;
    bool enable_e3_glossy_ground;
    float e3_ground_roughness_scale;
    float e3_ground_fresnel_boost;

    float e3_ground_bloom_boost;
    bool enable_foliage_translucency;
    float foliage_translucency_strength;
    bool enable_roach_satin_coat;

    float roach_satin_strength;
    bool enable_sssss;
    float sssss_strength;
    float sssss_radius;

    bool enable_cas;
    float cas_sharpening;
    float2 dlaa_jitter_pixels;

    float w2_dialogue_min_focus_distance;
    bool enable_ssilvb;
    float ssilvb_gi_intensity;
    float ssilvb_ao_strength;

    float ssilvb_multi_bounce;
    float ssilvb_radius;
    int ssilvb_debug_view;
    bool enable_volumetric_fog;

    float volumetric_fog_intensity;
    float volumetric_fog_anisotropy;
    float volumetric_fog_height_falloff;
    float volumetric_fog_local_lights;

    bool enable_haircard_upgrade;
    float haircard_shine_strength;
    float haircard_ao_strength;
    bool enable_foliage_micro_sheen;

    bool enable_hiz_ssr;
    float hiz_ssr_intensity;
    float hiz_ssr_max_roughness;
    float hiz_ssr_thickness;

    bool enable_rain_wetness;
    float rain_wetness_strength;
    float rain_puddle_coverage;
    float rain_ripple_intensity;

    float dynamic_rain_wetness;
    bool enable_local_pcss;
    float local_pcss_strength;
    float local_pcss_softness;

    bool enable_aerial_perspective;
    float aerial_perspective_strength;
    float aerial_rayleigh_strength;
    float aerial_height_falloff;

    bool enable_auto_exposure;
    float auto_exposure_speed_up;
    float auto_exposure_speed_down;
    bool enable_local_tonemapping;

    float local_tonemap_shadows;
    float local_tonemap_highlights;
    bool enable_purkinje;
    float purkinje_strength;

    bool enable_debanding;
    bool enable_heat_haze;
    float heat_haze_strength;
    bool enable_e3_senses_fire;

    float e3_senses_fire_strength;
    bool enable_long_range_sss;
    bool enable_micro_shadowing;
    float micro_shadow_strength;

    bool enable_multiscatter_ggx;
    bool enable_bent_hemi_ambient;
    float bent_hemi_strength;
    bool enable_night_rim;

    float night_rim_strength;
    bool enable_snow_glints;
    float snow_glint_strength;
    bool enable_rain_streaks;

    float rain_streak_strength;
    bool enable_valley_fog;
    float valley_fog_density;
    float valley_fog_height_offset;

    bool enable_physical_sky;
    float physical_sky_strength;
    bool enable_shallow_water_abs;
    float shallow_water_abs_strength;

    bool enable_e3_bloom_shaping;
    float e3_bloom_threshold;
    float e3_bloom_knee;
    float e3_fog_color_split;
}

#define TONEMAP_MODE_VANILLA 0
#define TONEMAP_MODE_BLITZFX 1
#define TONEMAP_MODE_AGX 2
#define TONEMAP_MODE_GT 3
#define TONEMAP_MODE_KHRONOS_PBR_NEUTRAL 4

#define DEBUG_VIEW_MODE_OFF 0
#define DEBUG_VIEW_MODE_DEPTH 1
#define DEBUG_VIEW_MODE_ALBEDO 2
#define DEBUG_VIEW_MODE_NORMAL 3
#define DEBUG_VIEW_MODE_ROUGHNESS 4
#define DEBUG_VIEW_MODE_SPECULAR 5
#define DEBUG_VIEW_MODE_AO 6
#define DEBUG_VIEW_MODE_SHADOW 7

float GetDepthSimilarity(float center_depth, float sample_depth, float threshold_scale)
{
    float depth_difference = abs(center_depth - sample_depth);
    float sigma = depth_similarity_sigma * center_depth * threshold_scale;
    return exp(-Square(depth_difference) / Square(sigma));
}

float4 GetDepthSimilarity(float center_depth, float4 sample_depths, float threshold_scale)
{
    float4 depth_difference = abs(center_depth - sample_depths);
    float sigma = depth_similarity_sigma * center_depth * threshold_scale;
    return exp(-Square(depth_difference) / Square(sigma));
}

float3 ComputeHistoryNdc(float2 tex_coord, float device_depth)
{
    float4 world_position = float4(tex_coord * float2(2, -2) + float2(-1, 1), device_depth, 1);
    world_position = mul(inverse_view_projection_matrix, world_position);
    world_position.xyz /= world_position.w;

    float4 history_clip = mul(history_view_projection_matrix, float4(world_position.xyz, 1));
    float3 history_ndc = history_clip.xyz / history_clip.w;
    return history_ndc;
}

/*
 * Most precise but expensive method.
 */
float2 ComputeTemporalReprojectionVector(float2 tex_coord, float device_depth)
{
    float3 world_position = NdcToWorldPosition(float3(tex_coord * float2(2, -2) + float2(-1, 1), device_depth));

    float4 history_clip = mul(history_view_projection_matrix, float4(world_position.xyz, 1));
    float3 history_ndc = history_clip.xyz / history_clip.w;
    float2 history_tex_coord = NdcXYToTexCoord(history_ndc.xy);

    float4 clip = mul(view_projection_matrix, float4(world_position.xyz, 1));
    float3 ndc = clip.xyz / clip.w;
    float2 tex_coord_current = NdcXYToTexCoord(ndc.xy);

    return history_tex_coord - tex_coord_current;
}

float3 ComputeTemporalReprojectionVectorWithDepth(float2 tex_coord, float device_depth)
{
    float3 world_position = NdcToWorldPosition(float3(tex_coord * float2(2, -2) + float2(-1, 1), device_depth));

    float4 history_clip = mul(history_view_projection_matrix, float4(world_position.xyz, 1));
    float3 history_ndc = history_clip.xyz / history_clip.w;
    float2 history_tex_coord = NdcXYToTexCoord(history_ndc.xy);

    float4 clip = mul(view_projection_matrix, float4(world_position.xyz, 1));
    float3 ndc = clip.xyz / clip.w;
    float2 tex_coord_current = NdcXYToTexCoord(ndc.xy);

    return float3(history_tex_coord - tex_coord_current, history_ndc.z - ndc.z);
}

float3 ComputeHistoryNdcUnjittered(float2 tex_coord, float device_depth)
{
    float4 world_position = float4(tex_coord * float2(2, -2) + float2(-1, 1), device_depth, 1);
    world_position = mul(inverse_view_projection_matrix, world_position);
    world_position.xyz /= world_position.w;

    float4 history_clip = mul(history_view_projection_matrix, float4(world_position.xyz, 1));
    float3 history_ndc = history_clip.xyz / history_clip.w;
    history_ndc.xy -= taa_jitter * 0.5;
    return history_ndc;
}

float Alpha(float convergence_time)
{
    return exp(-frame_time_seconds / convergence_time);
}

#endif