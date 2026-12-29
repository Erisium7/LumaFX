#include "gui.h"
#include "nvidia_sdk.h"
#include "external/imgui/imgui_hotkey.h"
#include "windows.h"

void w3::gui::InitializeStyle()
{
    ImGuiStyle& style = ImGui::GetStyle();

    style.Colors[ImGuiCol_Text] = ImVec4(0.86f, 0.93f, 0.89f, 0.78f);
    style.Colors[ImGuiCol_TextDisabled] = ImVec4(0.86f, 0.93f, 0.89f, 0.28f);
    style.Colors[ImGuiCol_WindowBg] = ImVec4(0.13f, 0.14f, 0.17f, 0.85f);
    style.Colors[ImGuiCol_Border] = ImVec4(0.31f, 0.31f, 1.00f, 0.00f);
    style.Colors[ImGuiCol_BorderShadow] = ImVec4(0.00f, 0.00f, 0.00f, 0.00f);
    style.Colors[ImGuiCol_FrameBg] = ImVec4(0.20f, 0.22f, 0.27f, 1.00f);
    style.Colors[ImGuiCol_FrameBgHovered] = ImVec4(0.92f, 0.18f, 0.29f, 0.78f);
    style.Colors[ImGuiCol_FrameBgActive] = ImVec4(0.92f, 0.18f, 0.29f, 1.00f);
    style.Colors[ImGuiCol_TitleBg] = ImVec4(0.20f, 0.22f, 0.27f, 1.00f);
    style.Colors[ImGuiCol_TitleBgCollapsed] = ImVec4(0.20f, 0.22f, 0.27f, 0.75f);
    style.Colors[ImGuiCol_TitleBgActive] = ImVec4(0.92f, 0.18f, 0.29f, 1.00f);
    style.Colors[ImGuiCol_MenuBarBg] = ImVec4(0.20f, 0.22f, 0.27f, 0.47f);
    style.Colors[ImGuiCol_ScrollbarBg] = ImVec4(0.20f, 0.22f, 0.27f, 1.00f);
    style.Colors[ImGuiCol_ScrollbarGrab] = ImVec4(0.09f, 0.15f, 0.16f, 1.00f);
    style.Colors[ImGuiCol_ScrollbarGrabHovered] = ImVec4(0.92f, 0.18f, 0.29f, 0.78f);
    style.Colors[ImGuiCol_ScrollbarGrabActive] = ImVec4(0.92f, 0.18f, 0.29f, 1.00f);
    style.Colors[ImGuiCol_CheckMark] = ImVec4(0.71f, 0.22f, 0.27f, 1.00f);
    style.Colors[ImGuiCol_SliderGrab] = ImVec4(0.47f, 0.77f, 0.83f, 0.14f);
    style.Colors[ImGuiCol_SliderGrabActive] = ImVec4(0.92f, 0.18f, 0.29f, 1.00f);
    style.Colors[ImGuiCol_Button] = ImVec4(0.47f, 0.77f, 0.83f, 0.14f);
    style.Colors[ImGuiCol_ButtonHovered] = ImVec4(0.92f, 0.18f, 0.29f, 0.86f);
    style.Colors[ImGuiCol_ButtonActive] = ImVec4(0.92f, 0.18f, 0.29f, 1.00f);
    style.Colors[ImGuiCol_Header] = ImVec4(0.92f, 0.18f, 0.29f, 0.76f);
    style.Colors[ImGuiCol_HeaderHovered] = ImVec4(0.92f, 0.18f, 0.29f, 0.86f);
    style.Colors[ImGuiCol_HeaderActive] = ImVec4(0.92f, 0.18f, 0.29f, 1.00f);
    style.Colors[ImGuiCol_Separator] = ImVec4(0.14f, 0.16f, 0.19f, 1.00f);
    style.Colors[ImGuiCol_SeparatorHovered] = ImVec4(0.92f, 0.18f, 0.29f, 0.78f);
    style.Colors[ImGuiCol_SeparatorActive] = ImVec4(0.92f, 0.18f, 0.29f, 1.00f);
    style.Colors[ImGuiCol_ResizeGrip] = ImVec4(0.47f, 0.77f, 0.83f, 0.04f);
    style.Colors[ImGuiCol_ResizeGripHovered] = ImVec4(0.92f, 0.18f, 0.29f, 0.78f);
    style.Colors[ImGuiCol_ResizeGripActive] = ImVec4(0.92f, 0.18f, 0.29f, 1.00f);
    style.Colors[ImGuiCol_PlotLines] = ImVec4(0.86f, 0.93f, 0.89f, 0.63f);
    style.Colors[ImGuiCol_PlotLinesHovered] = ImVec4(0.92f, 0.18f, 0.29f, 1.00f);
    style.Colors[ImGuiCol_PlotHistogram] = ImVec4(0.86f, 0.93f, 0.89f, 0.63f);
    style.Colors[ImGuiCol_PlotHistogramHovered] = ImVec4(0.92f, 0.18f, 0.29f, 1.00f);
    style.Colors[ImGuiCol_TextSelectedBg] = ImVec4(0.92f, 0.18f, 0.29f, 0.43f);
    style.Colors[ImGuiCol_PopupBg] = ImVec4(0.20f, 0.22f, 0.27f, 0.9f);
    style.Colors[ImGuiCol_ModalWindowDarkening] = ImVec4(0.20f, 0.22f, 0.27f, 0.73f);
}
void w3::gui::ScaleGUI(float scale)
{
    static float previous_scale = 1.0f;

    ImGui::GetIO().FontGlobalScale = scale;

    ImGuiStyle& style = ImGui::GetStyle();

    style.ScaleAllSizes(scale / previous_scale);
    previous_scale = scale;
}
bool w3::gui::HandleInput(Configuration& config, bool is_blitz_fx_enabled)
{
    static const float max_window_width = 0.9f;
    bool toggle_blitz_fx = false;
    if (is_blitz_fx_enabled)
    {
        if (ImGui::Button("Disable BlitzFX"))
        {
            toggle_blitz_fx = true;
        }
    }
    else
    {
        if (ImGui::Button("Enable BlitzFX"))
        {
            toggle_blitz_fx = true;
        }
    }

    if (is_blitz_fx_enabled)
    {
        ImGui::Dummy(ImVec2(0.0f, 13.0f));
    }
    else
    {
        ImGui::TextColored(ImVec4(1.0f, 0.0f, 0.0f, 1.0f), "BlitzFX is disabled");
    }

    static const char* options[] = {"Disable", "1", "2", "3", "4"};
    ImGui::Text("Force VSync Interval");
    ImGui::SameLine();
    ImGui::PushItemWidth(ImGui::GetWindowWidth() * 0.3f);
    ImGui::Combo("##label", &config.v_sync_interval, options, 5);
    ImGui::PushItemWidth(ImGui::GetWindowWidth() * max_window_width);

    if (ImGui::CollapsingHeader("Key Bindings"))
    {
        ImGui::Hotkey("Toggle BlitzFX ", &config.toggle_blitz_fx_key);
        ImGui::Hotkey("Open Settings  ", &config.open_settings_key);
    }

    if (ImGui::CollapsingHeader("Lighting"))
    {
        ImGui::Checkbox("Soft Shadows", &config.enable_soft_shadows);
        ImGui::Checkbox("Contact Shadows", &config.enable_contact_shadows);

        static const char* options_2[] = {"Low", "Medium", "High", "Ultra"};
        ImGui::Text("HairWorks Shadow Quality");
        ImGui::SameLine();
        ImGui::PushItemWidth(ImGui::GetWindowWidth() * 0.25f);
        ImGui::Combo("##hwq", &config.hairworks_shadow_quality, options_2, 4);
        ImGui::PushItemWidth(ImGui::GetWindowWidth() * max_window_width);

        ImGui::Checkbox("Physical Ambient Occlusion", &config.physical_ao);
        ImGui::Checkbox("Unify Player Light Influence", &config.unify_player_light_influence);
        ImGui::DragFloat("##slider3", &config.player_light_scale, 0.01, 0.0, 1.0, "Player Light Scale = %.2f");
        config.player_light_scale = std::clamp(config.player_light_scale, 0.0f, 1.0f);

        ImGui::Checkbox("PBR Lighting", &config.enable_pbr_lighting);

        ImGui::Separator();
        ImGui::Checkbox("Bent Normals + Specular Occlusion", &config.enable_bent_normals_so);
        if (config.enable_bent_normals_so)
        {
            ImGui::DragFloat("##bent_normal_str", &config.bent_normal_strength, 0.01f, 0.0f, 1.0f, "Bent Normal Strength = %.2f");
            config.bent_normal_strength = std::clamp(config.bent_normal_strength, 0.0f, 1.0f);
            ImGui::DragFloat("##spec_occ_str", &config.specular_occlusion_strength, 0.01f, 0.0f, 1.0f, "Specular Occlusion = %.2f");
            config.specular_occlusion_strength = std::clamp(config.specular_occlusion_strength, 0.0f, 1.0f);
        }
    }

    if (ImGui::CollapsingHeader("SSILVB (VBAO + VBGI + SVGF)"))
    {
        ImGui::Checkbox("Enable SSILVB (UE5 Reference GI+AO)", &config.enable_ssilvb);
        if (config.enable_ssilvb)
        {
            if (ImGui::Button("Apply UE5 Cinematic Reference Preset"))
            {
                config.ssilvb_gi_intensity = 0.90f;
                config.ssilvb_ao_strength = 0.88f;
                config.ssilvb_multi_bounce = 0.70f;
                config.ssilvb_radius = 2.8f;
                config.ssilvb_debug_view = 0;
            }
            ImGui::DragFloat("##ssilvb_gi", &config.ssilvb_gi_intensity, 0.02f, 0.0f, 2.5f, "VBGI Bounce Intensity = %.2f");
            config.ssilvb_gi_intensity = std::clamp(config.ssilvb_gi_intensity, 0.0f, 2.5f);
            ImGui::DragFloat("##ssilvb_ao", &config.ssilvb_ao_strength, 0.01f, 0.0f, 1.5f, "VBAO Strength = %.2f");
            config.ssilvb_ao_strength = std::clamp(config.ssilvb_ao_strength, 0.0f, 1.5f);
            ImGui::DragFloat("##ssilvb_mb", &config.ssilvb_multi_bounce, 0.01f, 0.0f, 1.0f, "Multi-Bounce Color Bleed = %.2f");
            config.ssilvb_multi_bounce = std::clamp(config.ssilvb_multi_bounce, 0.0f, 1.0f);
            ImGui::DragFloat("##ssilvb_rad", &config.ssilvb_radius, 0.05f, 0.6f, 6.0f, "Hi-Z Trace Radius (m) = %.2f");
            config.ssilvb_radius = std::clamp(config.ssilvb_radius, 0.6f, 6.0f);

            static const char* ssilvb_dbg_opts[] = { "Off", "VBGI Only", "VBAO Only" };
            ImGui::Text("SSILVB Debug");
            ImGui::SameLine();
            ImGui::PushItemWidth(ImGui::GetWindowWidth() * 0.35f);
            ImGui::Combo("##ssilvb_dbg", &config.ssilvb_debug_view, ssilvb_dbg_opts, 3);
            ImGui::PushItemWidth(ImGui::GetWindowWidth() * max_window_width);
        }
    }

    if (ImGui::CollapsingHeader("Volumetric Fog & Tree God-Rays"))
    {
        ImGui::Checkbox("Enable Volumetric Fog & God-Rays", &config.enable_volumetric_fog);
        if (config.enable_volumetric_fog)
        {
            ImGui::DragFloat("##volfog_int", &config.volumetric_fog_intensity, 0.01f, 0.0f, 1.5f, "Mist & Shaft Intensity = %.2f");
            config.volumetric_fog_intensity = std::clamp(config.volumetric_fog_intensity, 0.0f, 1.5f);
            ImGui::DragFloat("##volfog_aniso", &config.volumetric_fog_anisotropy, 0.01f, 0.2f, 0.90f, "God-Ray Focus (g) = %.2f");
            config.volumetric_fog_anisotropy = std::clamp(config.volumetric_fog_anisotropy, 0.2f, 0.90f);
            ImGui::DragFloat("##volfog_h", &config.volumetric_fog_height_falloff, 0.002f, 0.005f, 0.25f, "Valley Height Falloff = %.3f");
            config.volumetric_fog_height_falloff = std::clamp(config.volumetric_fog_height_falloff, 0.005f, 0.25f);
            ImGui::DragFloat("##volfog_loc", &config.volumetric_fog_local_lights, 0.01f, 0.0f, 1.5f, "Torch/Fire Mist Halo = %.2f");
            config.volumetric_fog_local_lights = std::clamp(config.volumetric_fog_local_lights, 0.0f, 1.5f);
        }
    }

    if (ImGui::CollapsingHeader("NVIDIA Reflex"))
    {
        static const char* reflex_options[] = { "Off", "On", "On + Boost" };
        ImGui::Text("Low Latency Mode");
        ImGui::SameLine();
        ImGui::PushItemWidth(ImGui::GetWindowWidth() * 0.35f);
        ImGui::Combo("##reflex_mode", &config.reflex_mode, reflex_options, 3);
        ImGui::PushItemWidth(ImGui::GetWindowWidth() * max_window_width);

        ImGui::DragInt("##reflex_fps_cap", &config.reflex_fps_limit, 1, 0, 360, "Reflex FPS Limit (0=Off) = %d");
        config.reflex_fps_limit = std::clamp(config.reflex_fps_limit, 0, 360);
        ImGui::TextColored(
            NvidiaSdkManager::Get().IsReflexAvailable() ? ImVec4(0.45f, 0.95f, 0.55f, 1.0f) : ImVec4(0.95f, 0.65f, 0.35f, 1.0f),
            "%s", NvidiaSdkManager::Get().GetReflexStatusText().c_str());
    }

    if (ImGui::CollapsingHeader("Stage 1: Atmosphere & Sharpness"))
    {
        ImGui::Checkbox("Two-Tone Fog (Mie Scattering)", &config.enable_mie_fog);
        if (config.enable_mie_fog)
        {
            ImGui::DragFloat("##mie_fog_aniso", &config.mie_fog_anisotropy, 0.01f, 0.1f, 0.92f, "Mie Anisotropy (g) = %.2f");
            config.mie_fog_anisotropy = std::clamp(config.mie_fog_anisotropy, 0.1f, 0.92f);
            ImGui::DragFloat("##mie_fog_int", &config.mie_fog_intensity, 0.01f, 0.0f, 2.0f, "Mie Intensity = %.2f");
            config.mie_fog_intensity = std::clamp(config.mie_fog_intensity, 0.0f, 2.0f);
            ImGui::Text("Warm Sunward Tint");
            ImGui::ColorEdit4("##mie_warm", reinterpret_cast<float*>(&config.mie_fog_warm_color), ImGuiColorEditFlags_NoAlpha);
            ImGui::Text("Cool Anti-Solar Tint");
            ImGui::ColorEdit4("##mie_cool", reinterpret_cast<float*>(&config.mie_fog_cool_color), ImGuiColorEditFlags_NoAlpha);
        }

        ImGui::Separator();
        ImGui::Checkbox("Cloud Shadows", &config.enable_cloud_shadows);
        if (config.enable_cloud_shadows)
        {
            ImGui::DragFloat("##cloud_sh_int", &config.cloud_shadow_intensity, 0.01f, 0.0f, 1.0f, "Cloud Shadow Intensity = %.2f");
            config.cloud_shadow_intensity = std::clamp(config.cloud_shadow_intensity, 0.0f, 1.0f);
            ImGui::DragFloat("##cloud_sh_scale", &config.cloud_shadow_scale, 0.02f, 0.2f, 3.0f, "Cloud Shadow Scale = %.2f");
            config.cloud_shadow_scale = std::clamp(config.cloud_shadow_scale, 0.2f, 3.0f);
            ImGui::DragFloat("##cloud_sh_speed", &config.cloud_shadow_speed, 0.02f, 0.0f, 3.0f, "Cloud Shadow Speed = %.2f");
            config.cloud_shadow_speed = std::clamp(config.cloud_shadow_speed, 0.0f, 3.0f);
        }

        ImGui::Separator();
        ImGui::Checkbox("AMD FidelityFX CAS (Pre-HUD)", &config.enable_cas);
        if (config.enable_cas)
        {
            ImGui::DragFloat("##cas_sharp", &config.cas_sharpening, 0.01f, 0.0f, 1.0f, "CAS Strength = %.2f");
            config.cas_sharpening = std::clamp(config.cas_sharpening, 0.0f, 1.0f);
        }
    }

    if (ImGui::CollapsingHeader("Stage 2: E3 Materials & Skin"))
    {
        ImGui::Checkbox("E3 Glossy Ground, Mud & Grass", &config.enable_e3_glossy_ground);
        if (config.enable_e3_glossy_ground)
        {
            ImGui::DragFloat("##e3_rough", &config.e3_ground_roughness_scale, 0.01f, 0.25f, 1.0f, "Ground Roughness Scale = %.2f");
            config.e3_ground_roughness_scale = std::clamp(config.e3_ground_roughness_scale, 0.25f, 1.0f);
            ImGui::DragFloat("##e3_fresnel", &config.e3_ground_fresnel_boost, 0.01f, 0.0f, 2.0f, "Grazing Fresnel Boost = %.2f");
            config.e3_ground_fresnel_boost = std::clamp(config.e3_ground_fresnel_boost, 0.0f, 2.0f);
            ImGui::DragFloat("##e3_bloom", &config.e3_ground_bloom_boost, 0.01f, 0.0f, 2.0f, "Griffin Hunt Bloom Lift = %.2f");
            config.e3_ground_bloom_boost = std::clamp(config.e3_ground_bloom_boost, 0.0f, 2.0f);
        }

        ImGui::Separator();
        ImGui::Checkbox("Foliage Backlit Translucency", &config.enable_foliage_translucency);
        if (config.enable_foliage_translucency)
        {
            ImGui::DragFloat("##fol_trans", &config.foliage_translucency_strength, 0.02f, 0.0f, 3.0f, "Backlit Translucency = %.2f");
            config.foliage_translucency_strength = std::clamp(config.foliage_translucency_strength, 0.0f, 3.0f);
        }
        ImGui::Checkbox("Foliage Cuticle Micro-Sheen", &config.enable_foliage_micro_sheen);

        ImGui::Separator();
        ImGui::Checkbox("Haircards Anisotropic Shine & AO", &config.enable_haircard_upgrade);
        if (config.enable_haircard_upgrade)
        {
            ImGui::DragFloat("##hair_shine", &config.haircard_shine_strength, 0.02f, 0.0f, 2.0f, "Haircards Shine / Grease = %.2f");
            config.haircard_shine_strength = std::clamp(config.haircard_shine_strength, 0.0f, 2.0f);
            ImGui::DragFloat("##hair_ao", &config.haircard_ao_strength, 0.02f, 0.0f, 1.5f, "Haircards Strand AO = %.2f");
            config.haircard_ao_strength = std::clamp(config.haircard_ao_strength, 0.0f, 1.5f);
        }

        ImGui::Separator();
        ImGui::Checkbox("Satin Roach Coat (Clearcoat)", &config.enable_roach_satin_coat);
        if (config.enable_roach_satin_coat)
        {
            ImGui::DragFloat("##roach_satin", &config.roach_satin_strength, 0.01f, 0.0f, 2.0f, "Satin Sheen Strength = %.2f");
            config.roach_satin_strength = std::clamp(config.roach_satin_strength, 0.0f, 2.0f);
        }

        ImGui::Separator();
        ImGui::Checkbox("Separable SSS (Skin SSSSS)", &config.enable_sssss);
        if (config.enable_sssss)
        {
            ImGui::DragFloat("##sssss_str", &config.sssss_strength, 0.01f, 0.0f, 2.0f, "Skin SSS Strength = %.2f");
            config.sssss_strength = std::clamp(config.sssss_strength, 0.0f, 2.0f);
            ImGui::DragFloat("##sssss_rad", &config.sssss_radius, 0.02f, 0.2f, 3.0f, "Skin SSS Radius = %.2f");
            config.sssss_radius = std::clamp(config.sssss_radius, 0.2f, 3.0f);
        }
    }

    if (ImGui::CollapsingHeader("Physical Sun"))
    {
        ImGui::Checkbox("Enable Physical Sun", &config.physical_sun);
        if (config.physical_sun)
        {
            static const char* options_3[] = { "Env", "Global" };
            ImGui::Text("Configuration Mode");
            ImGui::SameLine();
            ImGui::PushItemWidth(ImGui::GetWindowWidth() * 0.25f);
            int current_sun_config_mode = config.enable_custom_sun_radius ? 1 : 0;
            ImGui::Combo("##sun_config_mode", &current_sun_config_mode, options_3, 2);
            config.enable_custom_sun_radius = current_sun_config_mode == 1;
            ImGui::PushItemWidth(ImGui::GetWindowWidth() * max_window_width);
            if (config.enable_custom_sun_radius)
            {
                ImGui::DragFloat("##slider2", &config.sun_radius, 0.01, 0.2, 8.0, "Sun Size = %.2f");
                config.sun_radius = std::clamp(config.sun_radius, 0.2f, 8.0f);
            }
        }
    }

    if (ImGui::CollapsingHeader("Aurora"))
    {
        ImGui::Checkbox("Enable Aurora", &config.enable_aurora);

        if (config.enable_aurora)
        {
            ImGui::DragFloat("##aurorabrightness", &config.aurora_brightness, 0.01, 1.0f, 1000.0f, "Aurora Brightness = %.2f");
            config.aurora_brightness = std::clamp(config.aurora_brightness, 1.0f, 1000.0f);
            ImGui::Text("Aurora Color Bottom");
            ImGui::ColorEdit4("##ACB", reinterpret_cast<float*>(&config.aurora_color_bottom), ImGuiColorEditFlags_NoAlpha);
            ImGui::Text("Aurora Color Top");
            ImGui::ColorEdit4("##ACT", reinterpret_cast<float*>(&config.aurora_color_top), ImGuiColorEditFlags_NoAlpha);
        }
    }

    if (ImGui::CollapsingHeader("Water"))
    {
        ImGui::Checkbox("Enable Water", &config.enable_water);

        if (config.enable_water)
        {
            static const char* options_3[] = {"Env", "Global"};
            ImGui::Text("Configuration Mode");
            ImGui::SameLine();
            ImGui::PushItemWidth(ImGui::GetWindowWidth() * 0.25f);
            int current_water_config_mode = config.water_config_mode;
            ImGui::Combo("##wcm", &current_water_config_mode, options_3, 2);
            config.water_config_mode = static_cast<CONFIG_MODE>(current_water_config_mode);
            ImGui::PushItemWidth(ImGui::GetWindowWidth() * max_window_width);
            if (config.water_config_mode == CONFIG_MODE_GLOBAL)
            {
                ImGui::Text("Underwater Fog Color");
                ImGui::ColorEdit4("##UFC", reinterpret_cast<float*>(&config.underwater_fog_color), ImGuiColorEditFlags_NoAlpha);
                ImGui::DragFloat("##underwaterFogDensity", &config.underwater_fog_density, 0.001, 0.0, 2.0,
                                 "Underwater Fog Density = %.3f");
                config.underwater_fog_density = std::clamp(config.underwater_fog_density, 0.0f, 2.0f);
            }
            else
            {
                ImGui::DragFloat("##underwaterFogColorMaxLuma", &config.underwater_fog_color_max_luma, 0.001, 0.0, 1.0,
                                 "Underwater Fog Color Max Luma = %.3f");
                config.underwater_fog_color_max_luma = std::clamp(config.underwater_fog_color_max_luma, 0.0f, 1.0f);
                ImGui::DragFloat("##underwaterFogDensityScale", &config.underwater_fog_density_scale, 0.001, 0.0, 10.0,
                                 "Underwater Fog Density Scale = %.3f");
                config.underwater_fog_density_scale = std::clamp(config.underwater_fog_density_scale, 0.0f, 10.0f);
            }

            ImGui::DragFloat("##underwaterFogAnisotropy", &config.underwater_fog_anisotropy, 0.001, 0.0, 0.9,
                             "Underwater Fog Anisotropy = %.3f");
            config.underwater_fog_anisotropy = std::clamp(config.underwater_fog_anisotropy, 0.0f, 0.9f);
            ImGui::DragFloat("##slider_underwater_fog_diffusion", &config.underwater_fog_diffusion, 0.001, 0.0, 1.0,
                             "Underwater Fog Diffusion = %.3f");
            config.underwater_fog_diffusion = std::clamp(config.underwater_fog_diffusion, 0.0f, 1.0f);
            ImGui::DragFloat("##waterDepthScale", &config.water_depth_scale, 0.01, 1.0, 2.0, "Water Depth Scale = %.2f");
            config.water_depth_scale = std::clamp(config.water_depth_scale, 1.0f, 2.0f);
        }
    }

    if (ImGui::CollapsingHeader("Rain"))
    {
        ImGui::Checkbox("Refractive Raindrops", &config.enable_refractive_raindrops);
        ImGui::Checkbox("Dynamic Rain Wetness & Puddle Ripples", &config.enable_rain_wetness);
        if (config.enable_rain_wetness)
        {
            ImGui::DragFloat("##rain_wet_str", &config.rain_wetness_strength, 0.01f, 0.0f, 1.5f, "Wetness Strength = %.2f");
            config.rain_wetness_strength = std::clamp(config.rain_wetness_strength, 0.0f, 1.5f);
            ImGui::DragFloat("##rain_puddle_cov", &config.rain_puddle_coverage, 0.01f, 0.0f, 1.0f, "Puddle Coverage = %.2f");
            config.rain_puddle_coverage = std::clamp(config.rain_puddle_coverage, 0.0f, 1.0f);
            ImGui::DragFloat("##rain_ripple_int", &config.rain_ripple_intensity, 0.01f, 0.0f, 1.5f, "Puddle Ripple Intensity = %.2f");
            config.rain_ripple_intensity = std::clamp(config.rain_ripple_intensity, 0.0f, 1.5f);
            ImGui::DragFloat("##rain_wet_ovr", &config.rain_wetness_override, 0.01f, 0.0f, 1.0f, "Manual Wetness Override (Test) = %.2f");
            config.rain_wetness_override = std::clamp(config.rain_wetness_override, 0.0f, 1.0f);
            ImGui::Checkbox("Triplanar Rain Streaks (Walls & Armor)", &config.enable_rain_streaks);
            if (config.enable_rain_streaks)
            {
                ImGui::DragFloat("##rain_streak_str", &config.rain_streak_strength, 0.01f, 0.0f, 1.5f, "Rain Streak Strength = %.2f");
                config.rain_streak_strength = std::clamp(config.rain_streak_strength, 0.0f, 1.5f);
            }
        }
    }

    if (ImGui::CollapsingHeader("Hi-Z Screen-Space Reflections (SSR)"))
    {
        ImGui::Checkbox("Enable Hi-Z SSR (Roads, Puddles, Armor)", &config.enable_hiz_ssr);
        if (config.enable_hiz_ssr)
        {
            ImGui::DragFloat("##ssr_int", &config.hiz_ssr_intensity, 0.01f, 0.0f, 1.5f, "SSR Intensity = %.2f");
            config.hiz_ssr_intensity = std::clamp(config.hiz_ssr_intensity, 0.0f, 1.5f);
            ImGui::DragFloat("##ssr_maxr", &config.hiz_ssr_max_roughness, 0.01f, 0.15f, 0.85f, "Max Roughness = %.2f");
            config.hiz_ssr_max_roughness = std::clamp(config.hiz_ssr_max_roughness, 0.15f, 0.85f);
            ImGui::DragFloat("##ssr_thick", &config.hiz_ssr_thickness, 0.01f, 0.10f, 1.20f, "Ray Thickness = %.2f");
            config.hiz_ssr_thickness = std::clamp(config.hiz_ssr_thickness, 0.10f, 1.20f);
        }
    }

    if (ImGui::CollapsingHeader("Local Light PCSS Shadows (Torches)"))
    {
        ImGui::Checkbox("Enable Contact-Hardening Torch/Fire Shadows", &config.enable_local_pcss);
        if (config.enable_local_pcss)
        {
            ImGui::DragFloat("##lpcss_str", &config.local_pcss_strength, 0.01f, 0.0f, 1.0f, "Shadow Darkness = %.2f");
            config.local_pcss_strength = std::clamp(config.local_pcss_strength, 0.0f, 1.0f);
            ImGui::DragFloat("##lpcss_soft", &config.local_pcss_softness, 0.01f, 0.10f, 1.50f, "Penumbra Softness = %.2f");
            config.local_pcss_softness = std::clamp(config.local_pcss_softness, 0.10f, 1.50f);
        }
    }

    if (ImGui::CollapsingHeader("Physical Aerial Perspective (Rayleigh + Mie)"))
    {
        ImGui::Checkbox("Enable Physical Aerial Perspective", &config.enable_aerial_perspective);
        if (config.enable_aerial_perspective)
        {
            ImGui::DragFloat("##ap_str", &config.aerial_perspective_strength, 0.01f, 0.0f, 1.5f, "Aerial Perspective Strength = %.2f");
            config.aerial_perspective_strength = std::clamp(config.aerial_perspective_strength, 0.0f, 1.5f);
            ImGui::DragFloat("##ap_ray", &config.aerial_rayleigh_strength, 0.01f, 0.0f, 1.5f, "Rayleigh Blue Depth = %.2f");
            config.aerial_rayleigh_strength = std::clamp(config.aerial_rayleigh_strength, 0.0f, 1.5f);
            ImGui::DragFloat("##ap_h", &config.aerial_height_falloff, 0.01f, 0.1f, 1.5f, "Altitude Falloff = %.2f");
            config.aerial_height_falloff = std::clamp(config.aerial_height_falloff, 0.1f, 1.5f);
        }
        ImGui::Checkbox("Physical Atmospheric Sky (Rayleigh + Mie)", &config.enable_physical_sky);
        if (config.enable_physical_sky)
        {
            ImGui::DragFloat("##phys_sky_str", &config.physical_sky_strength, 0.01f, 0.0f, 1.0f, "Physical Sky Blend = %.2f");
            config.physical_sky_strength = std::clamp(config.physical_sky_strength, 0.0f, 1.0f);
        }
        ImGui::Checkbox("World-Space Valley & Swamp Fog (3D Noise)", &config.enable_valley_fog);
        if (config.enable_valley_fog)
        {
            ImGui::DragFloat("##vfog_den", &config.valley_fog_density, 0.01f, 0.0f, 1.5f, "Valley Mist Density = %.2f");
            config.valley_fog_density = std::clamp(config.valley_fog_density, 0.0f, 1.5f);
            ImGui::DragFloat("##vfog_h", &config.valley_fog_height_offset, 0.5f, -30.0f, 50.0f, "Valley Base Altitude Offset = %.1f");
            config.valley_fog_height_offset = std::clamp(config.valley_fog_height_offset, -30.0f, 50.0f);
        }
        ImGui::DragFloat("##e3_fog_split", &config.e3_fog_color_split, 0.01f, 0.0f, 1.0f, "E3 Two-Tone Fog (Amber-Brown / Blue-Green) = %.2f");
        config.e3_fog_color_split = std::clamp(config.e3_fog_color_split, 0.0f, 1.0f);
        if (ImGui::Button("Apply E3 2014 Crookback Bog Look"))
        {
            config.enable_mie_fog = true;
            config.mie_fog_intensity = 0.85f;
            config.mie_fog_anisotropy = 0.68f;
            config.e3_fog_color_split = 0.65f;
            config.enable_valley_fog = true;
            config.valley_fog_density = 0.65f;
            config.enable_e3_glossy_ground = true;
            config.e3_ground_roughness_scale = 0.52f;
            config.e3_ground_fresnel_boost = 1.05f;
            config.e3_ground_bloom_boost = 0.45f;
            config.local_tonemap_shadows = 0.15f;
            config.hdr_contrast = 1.06f;
            config.volumetric_fog_intensity = 0.30f;
        }
    }

    if (ImGui::CollapsingHeader("Next-Gen PBR, Exposure & Atmosphere"))
    {
        ImGui::Checkbox("Smooth Histogram Auto-Exposure (Eye Adaptation)", &config.enable_auto_exposure);
        if (config.enable_auto_exposure)
        {
            ImGui::DragFloat("##ae_up", &config.auto_exposure_speed_up, 0.05f, 0.2f, 6.0f, "Dark -> Bright Speed = %.2f");
            config.auto_exposure_speed_up = std::clamp(config.auto_exposure_speed_up, 0.2f, 6.0f);
            ImGui::DragFloat("##ae_dn", &config.auto_exposure_speed_down, 0.05f, 0.1f, 4.0f, "Bright -> Dark Speed = %.2f");
            config.auto_exposure_speed_down = std::clamp(config.auto_exposure_speed_down, 0.1f, 4.0f);
        }

        ImGui::Checkbox("Local Tonemapping (Shadow & Sky Detail)", &config.enable_local_tonemapping);
        if (config.enable_local_tonemapping)
        {
            ImGui::DragFloat("##lt_sh", &config.local_tonemap_shadows, 0.01f, 0.0f, 1.0f, "Shadow Detail Lift = %.2f");
            config.local_tonemap_shadows = std::clamp(config.local_tonemap_shadows, 0.0f, 1.0f);
            ImGui::DragFloat("##lt_hi", &config.local_tonemap_highlights, 0.01f, 0.0f, 1.0f, "Sky / Highlight Protection = %.2f");
            config.local_tonemap_highlights = std::clamp(config.local_tonemap_highlights, 0.0f, 1.0f);
        }

        ImGui::Checkbox("Purkinje Effect (Scotopic Night Vision)", &config.enable_purkinje);
        if (config.enable_purkinje)
        {
            ImGui::DragFloat("##purk_str", &config.purkinje_strength, 0.01f, 0.0f, 1.0f, "Night Vision Shift = %.2f");
            config.purkinje_strength = std::clamp(config.purkinje_strength, 0.0f, 1.0f);
        }

        ImGui::Checkbox("Blue Noise SDR Debanding (Sky & Fog)", &config.enable_debanding);
        ImGui::Checkbox("Multi-Scattering GGX (Turquin Metals/Stone)", &config.enable_multiscatter_ggx);
        ImGui::Checkbox("Long-Range Screen-Space Shadows", &config.enable_long_range_sss);

        ImGui::Checkbox("Micro-Shadowing (Grass & Cobblestones)", &config.enable_micro_shadowing);
        if (config.enable_micro_shadowing)
        {
            ImGui::DragFloat("##msh_str", &config.micro_shadow_strength, 0.01f, 0.0f, 1.2f, "Micro-Shadow Strength = %.2f");
            config.micro_shadow_strength = std::clamp(config.micro_shadow_strength, 0.0f, 1.2f);
        }

        ImGui::Checkbox("Hemisphere Ambient with Bent Normals", &config.enable_bent_hemi_ambient);
        if (config.enable_bent_hemi_ambient)
        {
            ImGui::DragFloat("##bhemi_str", &config.bent_hemi_strength, 0.01f, 0.0f, 1.2f, "Hemisphere Ambient Strength = %.2f");
            config.bent_hemi_strength = std::clamp(config.bent_hemi_strength, 0.0f, 1.2f);
        }

        ImGui::Checkbox("Subtle Nighttime Object Rim Scatter", &config.enable_night_rim);
        if (config.enable_night_rim)
        {
            ImGui::DragFloat("##nrim_str", &config.night_rim_strength, 0.01f, 0.0f, 1.2f, "Night Rim Strength = %.2f");
            config.night_rim_strength = std::clamp(config.night_rim_strength, 0.0f, 1.2f);
        }

        ImGui::Checkbox("Procedural Snow Glints (Skellige Ice Sparkles)", &config.enable_snow_glints);
        if (config.enable_snow_glints)
        {
            ImGui::DragFloat("##snow_str", &config.snow_glint_strength, 0.01f, 0.0f, 1.5f, "Snow Glint Intensity = %.2f");
            config.snow_glint_strength = std::clamp(config.snow_glint_strength, 0.0f, 1.5f);
        }

        ImGui::Checkbox("Physical Shallow Water Absorption", &config.enable_shallow_water_abs);
        if (config.enable_shallow_water_abs)
        {
            ImGui::DragFloat("##sw_abs", &config.shallow_water_abs_strength, 0.01f, 0.0f, 1.5f, "Shallow Water Absorption = %.2f");
            config.shallow_water_abs_strength = std::clamp(config.shallow_water_abs_strength, 0.0f, 1.5f);
        }

        ImGui::Checkbox("Heat Haze Above Fire & Igni", &config.enable_heat_haze);
        if (config.enable_heat_haze)
        {
            ImGui::DragFloat("##hh_str", &config.heat_haze_strength, 0.01f, 0.0f, 1.5f, "Heat Haze Strength = %.2f");
            config.heat_haze_strength = std::clamp(config.heat_haze_strength, 0.0f, 1.5f);
        }

        ImGui::Checkbox("E3 Fiery Witcher Senses Glow", &config.enable_e3_senses_fire);
        if (config.enable_e3_senses_fire)
        {
            ImGui::DragFloat("##e3s_str", &config.e3_senses_fire_strength, 0.01f, 0.0f, 1.5f, "Fiery Senses Strength = %.2f");
            config.e3_senses_fire_strength = std::clamp(config.e3_senses_fire_strength, 0.0f, 1.5f);
        }

        ImGui::Checkbox("E3 Jimenez Energy-Conserving Bloom Shaping", &config.enable_e3_bloom_shaping);
        if (config.enable_e3_bloom_shaping)
        {
            ImGui::DragFloat("##e3b_th", &config.e3_bloom_threshold, 0.02f, 0.1f, 4.0f, "Bloom Soft Threshold = %.2f");
            config.e3_bloom_threshold = std::clamp(config.e3_bloom_threshold, 0.1f, 4.0f);
            ImGui::DragFloat("##e3b_kn", &config.e3_bloom_knee, 0.02f, 0.1f, 1.5f, "Bloom Soft Knee = %.2f");
            config.e3_bloom_knee = std::clamp(config.e3_bloom_knee, 0.1f, 1.5f);
        }
    }

    if (ImGui::CollapsingHeader("Anti-aliasing"))
    {
        static const char* options_3[] = {"Vanilla", "Vanilla+", "TAA", "DLAA (NVIDIA)"};
        ImGui::Text("Anti-aliasing Method");
        ImGui::SameLine();
        ImGui::PushItemWidth(ImGui::GetWindowWidth() * 0.35f);
        int current_aa_method = config.anti_aliasing_method;
        ImGui::Combo("##aam", &current_aa_method, options_3, 4);
        config.anti_aliasing_method = static_cast<ANTI_ALIASING_METHOD>(current_aa_method);
        ImGui::PushItemWidth(ImGui::GetWindowWidth() * max_window_width);

        if (config.anti_aliasing_method == ANTI_ALIASING_METHOD_DLAA)
        {
            static const char* preset_options[] = { "Default", "J (Transformer)", "K (Transformer)", "L (DLSS 4.5)", "M (DLSS 4.5)" };
            ImGui::Text("DLAA Preset");
            ImGui::SameLine();
            ImGui::PushItemWidth(ImGui::GetWindowWidth() * 0.42f);
            ImGui::Combo("##dlaa_preset", &config.dlaa_preset, preset_options, 5);
            config.dlaa_preset = std::clamp(config.dlaa_preset, 0, 4);
            ImGui::PushItemWidth(ImGui::GetWindowWidth() * max_window_width);

            ImGui::TextColored(
                NvidiaSdkManager::Get().IsDlaaAvailable() ? ImVec4(0.45f, 0.95f, 0.55f, 1.0f) : ImVec4(0.95f, 0.65f, 0.35f, 1.0f),
                "%s", NvidiaSdkManager::Get().GetDlaaStatusText().c_str());
        }

        if (config.anti_aliasing_method == ANTI_ALIASING_METHOD_TAA)
        {
            ImGui::DragFloat("##slider_resolve_radius", &config.taa_resolve_filter_width, 0.001, 1.5f, 2.0,
                             "TAA Resolve Filter Width = %.3f");
            config.taa_resolve_filter_width = std::clamp(config.taa_resolve_filter_width, 1.5f, 2.0f);

            ImGui::DragFloat("##slider_history_sharpen", &config.taa_history_sharpening, 0.001, 0.0, 1.0, "TAA History Sharpening = %.3f");
            config.taa_history_sharpening = std::clamp(config.taa_history_sharpening, 0.0f, 1.0f);

            ImGui::DragFloat("##slider_sharpen", &config.taa_sharpening, 0.001, 0.0, 1.0, "TAA Post Sharpening = %.3f");
            config.taa_sharpening = std::clamp(config.taa_sharpening, 0.0f, 1.0f);
        }
    }

    if (ImGui::CollapsingHeader("HDR Post-processing"))
    {
        ImGui::Checkbox("Motion Blur", &config.enable_motion_blur);
        ImGui::DragFloat("##slider0", &config.bloom_scattering, 0.001, 0.0, 0.5, "Bloom Scattering = %.3f");
        config.bloom_scattering = std::clamp(config.bloom_scattering, 0.0f, 0.5f);

        static const char* tonemap_options[] = { "Vanilla", "BlitzFX (Hable)", "AgX", "GT Tonemap", "Khronos PBR Neutral" };
        ImGui::Text("Tonemapping");
        ImGui::SameLine();
        ImGui::PushItemWidth(ImGui::GetWindowWidth() * 0.45f);
        ImGui::Combo("##tonemap_mode", &config.tonemap_mode, tonemap_options, 5);
        config.enable_tonemap = (config.tonemap_mode != TONEMAP_MODE_VANILLA);
        ImGui::PushItemWidth(ImGui::GetWindowWidth() * max_window_width);

        ImGui::DragFloat("##slider00", &config.exposure_scale, 0.01, 0.1, 10, "Exposure Scale = %.2f");
        config.exposure_scale = std::clamp(config.exposure_scale, 0.1f, 10.0f);
        ImGui::DragFloat("##slider1", &config.hdr_saturation, 0.01, 0.0, 1.0, "HDR Saturation = %.2f");
        config.hdr_saturation = std::clamp(config.hdr_saturation, 0.0f, 1.0f);
        ImGui::DragFloat("##slider6", &config.hdr_contrast, 0.01, 0.5, 2.0, "HDR Contrast = %.2f");
        config.hdr_contrast = std::clamp(config.hdr_contrast, 0.5f, 2.0f);
        ImGui::Checkbox("HDR Color Filter", &config.enable_hdr_color_filter);
        if (config.enable_hdr_color_filter)
        {
            ImGui::ColorEdit4("##HDRCF", reinterpret_cast<float*>(&config.hdr_color_filter), ImGuiColorEditFlags_NoAlpha);
        }
    }
    if (ImGui::CollapsingHeader("Vignette"))
    {
        ImGui::DragFloat("##slider7", &config.vignette_intensity, 0.01, 0.0, 1.0, "Vignette Intensity = %.2f");
        config.vignette_intensity = std::clamp(config.vignette_intensity, 0.0f, 1.0f);
        ImGui::DragFloat("##slider8", &config.vignette_exponent, 0.01, 1.0, 10.0, "Vignette Shape = %.2f");
        config.vignette_exponent = std::clamp(config.vignette_exponent, 1.0f, 10.0f);
        ImGui::DragFloat("##slider9", &config.vignette_start_offset, 0.01, 0.0, 1.0, "Vignette Offset = %.2f");
        config.vignette_start_offset = std::clamp(config.vignette_start_offset, 0.0f, 1.0f);
    }

    if (ImGui::CollapsingHeader("Cinematic Borders"))
    {
        ImGui::DragFloat("##slider4", &config.cinematic_border_gameplay, 0.01, 0.0, 0.9, "Cinematic Borders Gameplay = %.2f");
        config.cinematic_border_gameplay = std::clamp(config.cinematic_border_gameplay, 0.0f, 0.9f);

        ImGui::DragFloat("##slider5", &config.cinematic_border_cutscene, 0.01, 0.0, 0.9, "Cinematic Borders Cutscene = %.2f");
        config.cinematic_border_cutscene = std::clamp(config.cinematic_border_cutscene, 0.0f, 0.9f);
    }

    if (ImGui::CollapsingHeader("Gameplay Depth of Field"))
    {
        static const char* options_4[] = { "Vanilla", "Bokeh" };
        ImGui::Text("Blur Type");
        ImGui::SameLine();
        ImGui::PushItemWidth(ImGui::GetWindowWidth() * 0.3f);
        int current_dof_blur_type = config.gameplay_dof_blur_type;
        ImGui::Combo("##dof_blur_type", &current_dof_blur_type, options_4, 2);
        config.gameplay_dof_blur_type = static_cast<DEPTH_OF_FIELD_BLUR_TYPE>(current_dof_blur_type);
        ImGui::PushItemWidth(ImGui::GetWindowWidth() * max_window_width);

        if (config.gameplay_dof_blur_type == DEPTH_OF_FIELD_BLUR_TYPE_BOKEH)
        {
            ImGui::Checkbox("Witcher 2 Cinematic Bokeh Profile", &config.enable_w2_cinematic_dof);
            if (config.enable_w2_cinematic_dof)
            {
                ImGui::DragFloat("##w2_bokeh_boost", &config.w2_dof_bokeh_boost, 0.02f, 0.0f, 3.0f, "Bokeh Disc Brightness = %.2f");
                config.w2_dof_bokeh_boost = std::clamp(config.w2_dof_bokeh_boost, 0.0f, 3.0f);
                ImGui::DragFloat("##w2_creamy", &config.w2_dof_creamy_strength, 0.02f, 0.5f, 2.5f, "Creamy Blur Profile = %.2f");
                config.w2_dof_creamy_strength = std::clamp(config.w2_dof_creamy_strength, 0.5f, 2.5f);
                ImGui::Checkbox("Dialogue / Cutscene Bokeh Profile", &config.enable_w2_dialogue_dof);
                if (config.enable_w2_dialogue_dof)
                {
                    ImGui::DragFloat("##w2_dlg_int", &config.w2_dialogue_dof_intensity, 0.01f, 0.0f, 1.0f, "Dialogue Bokeh Intensity = %.2f");
                    config.w2_dialogue_dof_intensity = std::clamp(config.w2_dialogue_dof_intensity, 0.0f, 1.0f);
                    ImGui::DragFloat("##w2_dlg_min", &config.w2_dialogue_min_focus_distance, 0.05f, 0.9f, 2.5f, "Ignore Foreground Closer Than (m) = %.2f");
                    config.w2_dialogue_min_focus_distance = std::clamp(config.w2_dialogue_min_focus_distance, 0.9f, 2.5f);
                }
            }
        }

        static const char* options_3[] = { "Env", "Global" };
        ImGui::Text("Configuration Mode");
        ImGui::SameLine();
        ImGui::PushItemWidth(ImGui::GetWindowWidth() * 0.25f);
        int current_dof_config_mode = config.gameplay_dof_config_mode;
        ImGui::Combo("##dofcm", &current_dof_config_mode, options_3, 2);
        config.gameplay_dof_config_mode = static_cast<CONFIG_MODE>(current_dof_config_mode);
        ImGui::PushItemWidth(ImGui::GetWindowWidth() * max_window_width);
        if (config.gameplay_dof_config_mode == CONFIG_MODE_GLOBAL || (config.gameplay_dof_blur_type == DEPTH_OF_FIELD_BLUR_TYPE_BOKEH && config.enable_w2_cinematic_dof))
        {
            ImGui::DragFloat("##slider_dof_0", &config.gameplay_dof_intensity, 0.01, 0.0, 1.0, "Gameplay Bokeh Intensity = %.2f");
            config.gameplay_dof_intensity = std::clamp(config.gameplay_dof_intensity, 0.0f, 1.0f);

            ImGui::DragFloat("##slider_dof_1", &config.gameplay_dof_focus_distance, 0.1, 0.0, config.gameplay_dof_blur_distance, "Focus Distance = %.1f");
            config.gameplay_dof_focus_distance = std::clamp(config.gameplay_dof_focus_distance, 0.0f, config.gameplay_dof_blur_distance);

            ImGui::DragFloat("##slider_dof_2", &config.gameplay_dof_blur_distance, 0.1, config.gameplay_dof_focus_distance, 10000.0f, "Blur Distance = %.1f");
            config.gameplay_dof_blur_distance = std::clamp(config.gameplay_dof_blur_distance, config.gameplay_dof_focus_distance, 10000.0f);
        }
        else
        {
            ImGui::DragFloat("##slider_dof_44", &config.gameplay_dof_intensity_scale, 0.1, 0.0, 100.0, "Intensity Scale = %.1f");
            config.gameplay_dof_intensity_scale = std::clamp(config.gameplay_dof_intensity_scale, 0.0f, 100.0f);
        }
    }

    if (ImGui::CollapsingHeader("LDR Post-processing"))
    {
        ImGui::Checkbox("Disable Original Color Filter", &config.disable_parametric_balance);
    }


    ImGui::Dummy(ImVec2(0.0f, 6.0f));
    if (ImGui::Button("Restore Default Settings"))
    {
        Configuration std_config;
        config = std_config;
    }

#ifndef PUBLIC_RELEASE
    static const char* debug_view_options[] = { "Off", "Depth", "Albedo", "Normal", "Roughness", "Specular", "AO", "Shadow"};
    ImGui::Text("Debug View");
    ImGui::SameLine();
    ImGui::PushItemWidth(ImGui::GetWindowWidth() * 0.35f);
    ImGui::Combo(" ", &config.debug_view_mode, debug_view_options, 8);
    ImGui::Text("Version 1.1.0 - Development");
#else
    ImGui::Dummy(ImVec2(0.0f, 12.0f));
    ImGui::Text("Version 1.1.0");
#endif
    ImGui::Text("Copyright (c) 2024 KnighTec");

    return toggle_blitz_fx;
}
