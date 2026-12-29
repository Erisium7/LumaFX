#include "post_processing_renderer.h"

#include <iostream>

#include "rendering/pipeline_state_manager.h"
#include "rendering/nvidia_sdk.h"

using namespace DirectX;
using namespace w3;
using namespace Microsoft::WRL;

void PostProcessingRenderer::Initialize()
{
	_post_processing_params_cbuffer.Create(true);
	_pipeline_state_manager.SetGlobalConstantBuffer(_post_processing_params_cbuffer.GetBuffer(), "_PostProcessingParams"_id);

    _history_taa_buffer = &_taa_buffer_0;
    _current_taa_buffer = &_taa_buffer_1;

    _half_res_depth_mask_velocity_buffers[0] = &_half_res_depth_mask_velocity_buffer_0;
    _half_res_depth_mask_velocity_buffers[1] = &_half_res_depth_mask_velocity_buffer_1;
    _half_res_depth_mask_velocity_buffers[2] = &_half_res_depth_mask_velocity_buffer_2;

    _luma_buffers[0] = &_luma_buffer_0;
    _luma_buffers[1] = &_luma_buffer_1;
    _luma_buffers[2] = &_luma_buffer_2;
    _luma_buffers[3] = &_luma_buffer_3;

    _prev_ssr_history = &_ssr_history_0;
    _curr_ssr_history = &_ssr_history_1;

    _prev_ssilvb_history = &_ssilvb_history_0;
    _curr_ssilvb_history = &_ssilvb_history_1;
    _prev_ssilvb_moments = &_ssilvb_moments_0;
    _curr_ssilvb_moments = &_ssilvb_moments_1;

    _prev_volfog_history = &_volfog_history_0;
    _curr_volfog_history = &_volfog_history_1;
    _prev_volfog_depth = &_volfog_depth_0;
    _curr_volfog_depth = &_volfog_depth_1;

    _prev_ae_adapted = &_ae_adapted_0;
    _curr_ae_adapted = &_ae_adapted_1;
}
void PostProcessingRenderer::Terminate()
{
	_post_processing_params_cbuffer.Release();
    _dlaa_velocity_buffer.Release();
    _dlaa_depth_buffer.Release();
    _dlaa_input_buffer.Release();
    _dlaa_output_buffer.Release();
    _dlaa_resolved_buffer.Release();
    _dlaa_bias_mask.Release();

    _hiz_depth_0.Release();
    _hiz_depth_1.Release();
    _hiz_depth_2.Release();
    _hiz_depth_3.Release();
    _half_normal_depth.Release();
    _half_radiance.Release();
    _ssr_history_0.Release();
    _ssr_history_1.Release();
    _ssilvb_history_0.Release();
    _ssilvb_history_1.Release();
    _ssilvb_moments_0.Release();
    _ssilvb_moments_1.Release();
    _volfog_history_0.Release();
    _volfog_history_1.Release();
    _volfog_depth_0.Release();
    _volfog_depth_1.Release();
    _ae_histogram.Release();
    _ae_adapted_0.Release();
    _ae_adapted_1.Release();
    _local_luma_0.Release();
    _local_luma_1.Release();
}
void PostProcessingRenderer::OnResize(int width, int height)
{
    RendererBase::OnResize(width, height);

    _previous_frame_raw_hdr_buffer.Release();
    _previous_frame_raw_hdr_buffer.Create(width, height);

    _taa_buffer_0.Release();
    _taa_buffer_0.Create(_resolution.x, _resolution.y);
    _taa_buffer_1.Release();
    _taa_buffer_1.Create(_resolution.x, _resolution.y);

    _half_res_depth_mask_velocity_buffer_0.Release();
    _half_res_depth_mask_velocity_buffer_0.Create(_resolution.x / 2, _resolution.y / 2);
    _half_res_depth_mask_velocity_buffer_1.Release();
    _half_res_depth_mask_velocity_buffer_1.Create(_resolution.x / 2, _resolution.y / 2);
    _half_res_depth_mask_velocity_buffer_2.Release();
    _half_res_depth_mask_velocity_buffer_2.Create(_resolution.x / 2, _resolution.y / 2);

    _luma_buffer_0.Release();
    _luma_buffer_0.Create(_resolution.x, _resolution.y);
    _luma_buffer_1.Release();
    _luma_buffer_1.Create(_resolution.x, _resolution.y);
    _luma_buffer_2.Release();
    _luma_buffer_2.Create(_resolution.x, _resolution.y);
    _luma_buffer_3.Release();
    _luma_buffer_3.Create(_resolution.x, _resolution.y);

    _taa_output_texture.Release();
    _taa_output_texture.Create(_resolution.x, _resolution.y);

    _bloomed_scene_buffer.Release();
    _bloomed_scene_buffer.Create(_resolution.x / 2, _resolution.y / 2);

    _dlaa_velocity_buffer.Release();
    _dlaa_velocity_buffer.Create(_resolution.x, _resolution.y);
    _dlaa_depth_buffer.Release();
    _dlaa_depth_buffer.Create(_resolution.x, _resolution.y);
    _dlaa_input_buffer.Release();
    _dlaa_input_buffer.Create(_resolution.x, _resolution.y);
    _dlaa_output_buffer.Release();
    _dlaa_output_buffer.Create(_resolution.x, _resolution.y);
    _dlaa_resolved_buffer.Release();
    _dlaa_resolved_buffer.Create(_resolution.x, _resolution.y);
    _dlaa_bias_mask.Release();
    _dlaa_bias_mask.Create(_resolution.x, _resolution.y);

    const int hw = max(1, _resolution.x / 2);
    const int hh = max(1, _resolution.y / 2);
    const int qw = max(1, hw / 2);
    const int qh = max(1, hh / 2);
    const int ew = max(1, qw / 2);
    const int eh = max(1, qh / 2);
    const int sw = max(1, ew / 2);
    const int sh = max(1, eh / 2);

    _hiz_depth_0.Release(); _hiz_depth_0.Create(hw, hh);
    _hiz_depth_1.Release(); _hiz_depth_1.Create(qw, qh);
    _hiz_depth_2.Release(); _hiz_depth_2.Create(ew, eh);
    _hiz_depth_3.Release(); _hiz_depth_3.Create(sw, sh);
    _half_normal_depth.Release(); _half_normal_depth.Create(hw, hh);
    _half_radiance.Release(); _half_radiance.Create(hw, hh);

    _ssr_history_0.Release(); _ssr_history_0.Create(hw, hh);
    _ssr_history_1.Release(); _ssr_history_1.Create(hw, hh);

    _ssilvb_history_0.Release(); _ssilvb_history_0.Create(hw, hh);
    _ssilvb_history_1.Release(); _ssilvb_history_1.Create(hw, hh);
    _ssilvb_moments_0.Release(); _ssilvb_moments_0.Create(hw, hh);
    _ssilvb_moments_1.Release(); _ssilvb_moments_1.Create(hw, hh);

    // Quarter-Res Volumetric Fog temporal buffers (4x faster than Half-Res!)
    _volfog_history_0.Release(); _volfog_history_0.Create(qw, qh);
    _volfog_history_1.Release(); _volfog_history_1.Create(qw, qh);
    _volfog_depth_0.Release();   _volfog_depth_0.Create(qw, qh);
    _volfog_depth_1.Release();   _volfog_depth_1.Create(qw, qh);

    // Histogram Auto-Exposure (64x1 bins + 1x1 adapted luminance) & 1/16 Local Tonemap Grid
    _ae_histogram.Release(); _ae_histogram.Create(64, 1);
    _ae_adapted_0.Release(); _ae_adapted_0.Create(1, 1);
    _ae_adapted_1.Release(); _ae_adapted_1.Create(1, 1);
    const int lw = max(1, _resolution.x / 16);
    const int lh = max(1, _resolution.y / 16);
    _local_luma_0.Release(); _local_luma_0.Create(lw, lh);
    _local_luma_1.Release(); _local_luma_1.Create(lw, lh);
}
void PostProcessingRenderer::DrawRainDrops(ID3D11DeviceContext* d3d_context, UINT index_count_per_instance, UINT instance_count,
    UINT start_index_location, INT base_vertex_location, UINT start_instance_location, ID3D11RenderTargetView* responsive_aa_rtv)
{
    if (index_count_per_instance < 500)
    {
        // skip because it might be the heat distortion cylinder
        d3d_context->DrawIndexedInstanced(index_count_per_instance, instance_count, start_index_location,
            base_vertex_location, start_instance_location);
        return;
    }

    // save original render targets
    ID3D11RenderTargetView* orig_rtvs[D3D11_SIMULTANEOUS_RENDER_TARGET_COUNT] = { nullptr };
    ComPtr<ID3D11DepthStencilView> orig_dsv;
    d3d_context->OMGetRenderTargets(D3D11_SIMULTANEOUS_RENDER_TARGET_COUNT, orig_rtvs, orig_dsv.GetAddressOf());

    ID3D11RenderTargetView* new_rtvs[2] = { orig_rtvs[0], responsive_aa_rtv };
    d3d_context->OMSetRenderTargets(2, new_rtvs, orig_dsv.Get());

    _pipeline_state_manager.SetShaderResourceView(_bloomed_scene_buffer.GetShaderResourceView(), SHADER_TYPE_PIXEL, 50);
    _pipeline_state_manager.BindShader("RainDropsPS"_id);
    _pipeline_state_manager.BindResourcesForCurrentShaders();
    d3d_context->DrawIndexedInstanced(index_count_per_instance, instance_count, start_index_location,
        base_vertex_location, start_instance_location);

    // restore original render targets
    d3d_context->OMSetRenderTargets(D3D11_SIMULTANEOUS_RENDER_TARGET_COUNT, orig_rtvs, orig_dsv.Get());

    for (int i = 0; i < D3D11_SIMULTANEOUS_RENDER_TARGET_COUNT; i++)
    {
        if (orig_rtvs[i] != nullptr)
        {
            orig_rtvs[i]->Release();
        }
    }
    // TODO: sample current frame on camera cut
}
void PostProcessingRenderer::DrawRainDropsBob(ID3D11DeviceContext* d3d_context, UINT index_count_per_instance, UINT instance_count,
    UINT start_index_location, INT base_vertex_location, UINT start_instance_location, ID3D11RenderTargetView* responsive_aa_rtv)
{
    // save original render targets
    ID3D11RenderTargetView* orig_rtvs[D3D11_SIMULTANEOUS_RENDER_TARGET_COUNT] = { nullptr };
    ComPtr<ID3D11DepthStencilView> orig_dsv;
    d3d_context->OMGetRenderTargets(D3D11_SIMULTANEOUS_RENDER_TARGET_COUNT, orig_rtvs, orig_dsv.GetAddressOf());

    ID3D11RenderTargetView* new_rtvs[2] = { orig_rtvs[0], responsive_aa_rtv };
    d3d_context->OMSetRenderTargets(2, new_rtvs, orig_dsv.Get());

    _pipeline_state_manager.SetShaderResourceView(_bloomed_scene_buffer.GetShaderResourceView(), SHADER_TYPE_PIXEL, 50);
    _pipeline_state_manager.BindShader("RainDropsBobPS"_id);
    _pipeline_state_manager.BindResourcesForCurrentShaders();
    d3d_context->DrawIndexedInstanced(index_count_per_instance, instance_count, start_index_location,
        base_vertex_location, start_instance_location);

    // restore original render targets
    d3d_context->OMSetRenderTargets(D3D11_SIMULTANEOUS_RENDER_TARGET_COUNT, orig_rtvs, orig_dsv.Get());

    for (int i = 0; i < D3D11_SIMULTANEOUS_RENDER_TARGET_COUNT; i++)
    {
        if (orig_rtvs[i] != nullptr)
        {
            orig_rtvs[i]->Release();
        }
    }
    // TODO: sample current frame on camera cut
}
void PostProcessingRenderer::HdrPostProcess(ID3D11DeviceContext* d3d_context, bool do_motion_blur, int tonemap_shader_index, bool do_bloom, bool do_taa,
                                            bool do_dlaa, bool do_sssss, bool do_w2_dof, bool do_ssilvb, bool do_hiz_ssr, bool do_local_pcss, bool do_volfog,
                                            bool do_heat_haze_or_senses, bool do_auto_exposure, bool do_local_tonemap,
                                            float dlaa_jitter_x, float dlaa_jitter_y, bool is_camera_cut, float frame_time_ms,
                                            int ssilvb_debug_view)
{
    const bool is_ssilvb_debug = do_ssilvb && (ssilvb_debug_view != 0);
    if (is_ssilvb_debug)
    {
        do_local_pcss = false;
        do_hiz_ssr = false;
        do_sssss = false;
        do_heat_haze_or_senses = false;
        do_volfog = false;
        do_w2_dof = false;
        do_bloom = false;
    }
    RenderTextureDescription render_texture_desc;
    render_texture_desc.bind_flags = RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV;
    render_texture_desc.format = DXGI_FORMAT_R11G11B10_FLOAT;
    render_texture_desc.width = _resolution.x;
    render_texture_desc.height = _resolution.y;
    RenderTexture* tmp_0 = RenderTexture::GetTemporary(render_texture_desc);
    RenderTexture* tmp_1 = RenderTexture::GetTemporary(render_texture_desc);
    RenderTexture* local_pcss_out = nullptr;
    RenderTexture* ssilvb_out = nullptr;
    RenderTexture* ssr_out = nullptr;
    RenderTexture* volfog_out = nullptr;
    RenderTexture* heat_senses_out = nullptr;
    RenderTexture* sssss_out = nullptr;
    RenderTexture* w2_dof_out = nullptr;

    ComPtr<ID3D11ShaderResourceView> hdr_scene_srv;
    d3d_context->PSGetShaderResources(0, 1, hdr_scene_srv.GetAddressOf());
    ID3D11ShaderResourceView* next_input_srv = hdr_scene_srv.Get();

    // Ensure _previous_frame_raw_hdr_buffer is globally bound BEFORE building shared Hi-Z / radiance cache
    _pipeline_state_manager.SetGlobalShaderResource(_previous_frame_raw_hdr_buffer.GetShaderResourceView(), "_previous_frame_raw_hdr_buffer"_id);

    // Build Shared Hi-Z Depth Pyramid + Half-Res Normal/Depth + Half-Res Radiance Cache ONCE per frame
    if (do_ssilvb || do_hiz_ssr || do_local_pcss)
    {
        BuildSharedHiZPyramid(d3d_context);
    }

    // 1. Contact-Hardening PCSS Soft Shadows for Local Lights (Torches, Campfires, Candles)
    if (do_local_pcss)
    {
        local_pcss_out = RenderTexture::GetTemporary(render_texture_desc);
        next_input_srv = DrawLocalLightPcss(d3d_context, next_input_srv, local_pcss_out);
    }

    // 2. SSILVB (Hi-Z Visibility Bitmask VBAO + Multi-Bounce VBGI + 3x3 SVGF Denoiser)
    if (do_ssilvb)
    {
        ssilvb_out = RenderTexture::GetTemporary(render_texture_desc);
        next_input_srv = DrawSsilvb(d3d_context, next_input_srv, ssilvb_out);
    }

    // 3. Hi-Z Screen-Space Reflections (SSR) for wet cobblestone roads, rain puddles, polished armor & water
    if (do_hiz_ssr)
    {
        ssr_out = RenderTexture::GetTemporary(render_texture_desc);
        next_input_srv = DrawHiZSsr(d3d_context, next_input_srv, ssr_out);
    }

    // Feed GI+SSR HDR output into _previous_frame_raw_hdr_buffer for next frame Multi-Bounce GI & SSR.
    // CRITICAL: Never feed SSILVB debug views (GI Only / AO Only) back into previous-frame radiance
    // or GI Only collapses into a pitch-black feedback loop!
    if (is_ssilvb_debug)
    {
        _previous_frame_raw_hdr_buffer.CopyFromSRV(d3d_context, 0, SHADER_TYPE_PIXEL);
    }
    else if (ssr_out != nullptr)
    {
        d3d_context->CopyResource(_previous_frame_raw_hdr_buffer.GetResource(), ssr_out->GetResource());
    }
    else if (ssilvb_out != nullptr)
    {
        d3d_context->CopyResource(_previous_frame_raw_hdr_buffer.GetResource(), ssilvb_out->GetResource());
    }
    else if (local_pcss_out != nullptr)
    {
        d3d_context->CopyResource(_previous_frame_raw_hdr_buffer.GetResource(), local_pcss_out->GetResource());
    }
    else
    {
        _previous_frame_raw_hdr_buffer.CopyFromSRV(d3d_context, 0, SHADER_TYPE_PIXEL);
    }
    _pipeline_state_manager.SetGlobalShaderResource(_previous_frame_raw_hdr_buffer.GetShaderResourceView(), "_previous_frame_raw_hdr_buffer"_id);

    // 4. Separable Subsurface Scattering (SSSSS) on skin pixels in HDR (runs BEFORE atmospheric rays & heat haze!)
    if (do_sssss)
    {
        sssss_out = RenderTexture::GetTemporary(render_texture_desc);
        next_input_srv = DrawSssss(d3d_context, next_input_srv, tmp_0, sssss_out);
    }

    // 5. Heat Haze above Fire/Igni + E3 Fiery Witcher Senses Glow (single fast combined pass!)
    if (do_heat_haze_or_senses)
    {
        heat_senses_out = RenderTexture::GetTemporary(render_texture_desc);
        next_input_srv = DrawHeatHazeAndSenses(d3d_context, next_input_srv, heat_senses_out);
    }

    // 6. Temporal AA (DLAA / TAA) BEFORE translucent volumetric god-rays so DLAA never smears rays with opaque MVs!
    bool temporal_aa_active = false;
    if (do_dlaa)
    {
        ID3D11ShaderResourceView* dlaa_srv = DrawDlaa(d3d_context, next_input_srv, dlaa_jitter_x, dlaa_jitter_y, is_camera_cut, frame_time_ms);
        if (dlaa_srv != nullptr)
        {
            next_input_srv = dlaa_srv;
            temporal_aa_active = true;
        }
        else
        {
            // Safe fallback to BlitzFX TAA if NGX DLAA is unsupported/unavailable
            do_taa = true;
        }
    }

    if (do_taa && !temporal_aa_active)
    {
        ComPtr<ID3D11ShaderResourceView> avg_luma_srv;
        d3d_context->PSGetShaderResources(1, 1, avg_luma_srv.GetAddressOf());

        ComPtr<ID3D11Buffer> tonemap_cbuffer;
        d3d_context->PSGetConstantBuffers(3, 1, tonemap_cbuffer.GetAddressOf());
        next_input_srv = DrawTaa(d3d_context, next_input_srv, tonemap_cbuffer.Get(), avg_luma_srv.Get(), tonemap_shader_index);
        temporal_aa_active = true;
    }

    // 7. Quarter-Res Shadow-Map Raymarched Volumetric Fog & Tree God-Rays (has its own temporal filter!)
    // Running after DLAA/TAA keeps shafts clean & airy in front of opaque surfaces with zero MV smearing.
    if (do_volfog)
    {
        volfog_out = RenderTexture::GetTemporary(render_texture_desc);
        next_input_srv = DrawVolumetricFog(d3d_context, next_input_srv, volfog_out);
    }

    // Witcher 2 Cinematic HDR Bokeh DoF (runs in full HDR before Bloom & Tonemap so highlights bloom into circular bokeh discs)
    if (do_w2_dof)
    {
        w2_dof_out = RenderTexture::GetTemporary(render_texture_desc);
        next_input_srv = DrawW2CinematicDof(d3d_context, next_input_srv, w2_dof_out);
    }

    if (do_bloom)
    {
        // Bloom
        int iteration_count = 9;
        RenderTexture* render_textures[12];
        RenderTexture* upsampled_render_textures[12];
        XMUINT2 resolutions[12];
        XMFLOAT4 texture_sizes[12];
        render_texture_desc.width = _resolution.x;
        render_texture_desc.height = _resolution.y;
        for (int i = 0; i < iteration_count; i++)
        {
            //if (i > 0)
            {
                render_textures[i] = RenderTexture::GetTemporary(render_texture_desc);
            }
            //if (i < iteration_count - 1)
            {
                upsampled_render_textures[i] = RenderTexture::GetTemporary(render_texture_desc);
            }
            resolutions[i] = { render_texture_desc.width, render_texture_desc.height };
            texture_sizes[i] = {
                static_cast<float>(resolutions[i].x), static_cast<float>(resolutions[i].y), 1.0f / resolutions[i].x, 1.0f / resolutions[i].y
            };
            render_texture_desc.width /= 2;
            render_texture_desc.height /= 2;
        }

        _post_processing_params_cbuffer->source_texture_size = texture_sizes[0];
        _post_processing_params_cbuffer->target_texture_size = texture_sizes[1];
        _post_processing_params_cbuffer.UploadBuffer();
        _pipeline_state_manager.SetShaderResourceView(next_input_srv, SHADER_TYPE_COMPUTE, 77);
        _pipeline_state_manager.SetUnorderedAccessView(render_textures[1]->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
        // Always use Karis firefly-free Jimenez 13-tap anti-flicker downsample on mip 0 for clean E3 bloom!
        _pipeline_state_manager.BindShader("DownsampleAntiFlickerCS"_id);
        _pipeline_state_manager.BindResourcesForCurrentShaders();
        d3d_context->Dispatch(std::ceil(resolutions[1].x / 8.0), std::ceil(resolutions[1].y / 8.0), 1);
        _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 77);
        _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);


        _pipeline_state_manager.BindShader("DownsampleCS"_id);
        _pipeline_state_manager.BindResourcesForCurrentShaders();
        for (int i = 1; i < iteration_count - 1; i++)
        {
            // downsample
            _post_processing_params_cbuffer->source_texture_size = texture_sizes[i];
            _post_processing_params_cbuffer->target_texture_size = texture_sizes[i + 1];
            _post_processing_params_cbuffer.UploadBuffer();
            _pipeline_state_manager.SetShaderResourceView(render_textures[i]->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 77);
            _pipeline_state_manager.SetUnorderedAccessView(render_textures[i + 1]->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);

            d3d_context->Dispatch(std::ceil(resolutions[i + 1].x / 8.0), std::ceil(resolutions[i + 1].y / 8.0), 1);
            _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 77);
            _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
        }


        _pipeline_state_manager.BindShader("UpsampleCS"_id);
        _pipeline_state_manager.BindResourcesForCurrentShaders();
        auto* last = render_textures[iteration_count - 1];
        RenderTexture* current;
        RenderTexture* target = nullptr;

        float weight = 1.0f / (iteration_count - 1);
        for (int i = iteration_count - 1; i > 1; i--)
        {
            current = render_textures[i - 1];
            target = upsampled_render_textures[i - 1];

            // upsample
            _post_processing_params_cbuffer->source_texture_size = texture_sizes[i];
            _post_processing_params_cbuffer->target_texture_size = texture_sizes[i - 1];
            if(i == iteration_count - 1)
            {
                _post_processing_params_cbuffer->bloom_upscale_weight_0 = weight;
            }
            else
            {
                _post_processing_params_cbuffer->bloom_upscale_weight_0 = 1;
            }
            _post_processing_params_cbuffer->bloom_upscale_weight_1 = weight;
            _post_processing_params_cbuffer.UploadBuffer();
            _pipeline_state_manager.SetShaderResourceView(last->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 77);
            _pipeline_state_manager.SetShaderResourceView(current->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 78);
            _pipeline_state_manager.SetUnorderedAccessView(target->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
            d3d_context->Dispatch(std::ceil(resolutions[i - 1].x / 8.0), std::ceil(resolutions[i - 1].y / 8.0), 1);
            _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 77);
            _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 78);
            _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);

            last = target;
        }

        d3d_context->CopyResource(_bloomed_scene_buffer.GetResource(), target->GetResource());

        // bloom combine
        _pipeline_state_manager.SetShaderResourceView(target->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 51);
        _pipeline_state_manager.SetShaderResourceView(next_input_srv, SHADER_TYPE_COMPUTE, 52);
        _post_processing_params_cbuffer->source_texture_size = _post_processing_params_cbuffer->target_texture_size;
        _post_processing_params_cbuffer.UploadBuffer();
        _pipeline_state_manager.SetUnorderedAccessView(tmp_1->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
        _pipeline_state_manager.BindShader("BloomCombineCS"_id);
        _pipeline_state_manager.BindResourcesForCurrentShaders();
        d3d_context->Dispatch(std::ceil(_resolution.x / 8.0), std::ceil(_resolution.y / 8.0), 1);
        _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
           
        for (int i = 0; i < iteration_count; i++)
        {
            //if (i > 0)
            {
                RenderTexture::ReleaseTemporary(render_textures[i]);
            }
            //if (i < iteration_count - 1)
            {
                RenderTexture::ReleaseTemporary(upsampled_render_textures[i]);
            }
        }
        
        next_input_srv = tmp_1->GetShaderResourceView();
    }

    // motion blur
    if (do_motion_blur)
    {
        RenderTextureDescription mb_mask_rtd;
        mb_mask_rtd.bind_flags = RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV;
        mb_mask_rtd.format = DXGI_FORMAT_R8_UNORM;
        mb_mask_rtd.width = _resolution.x;
        mb_mask_rtd.height = _resolution.y;
        RenderTexture* mb_mask = RenderTexture::GetTemporary(mb_mask_rtd);

        _pipeline_state_manager.BindShader("MotionBlurMaskCS"_id);
        _pipeline_state_manager.BindResourcesForCurrentShaders();

        _pipeline_state_manager.SetUnorderedAccessView(mb_mask->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
        d3d_context->Dispatch(std::ceil(_resolution.x / 8.0f), std::ceil(_resolution.y / 8.0f), 1);

        _pipeline_state_manager.RestoreOriginalPipelineState();

        // motion blur
        _pipeline_state_manager.SetShaderResourceView(mb_mask->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 51);
        _pipeline_state_manager.SetShaderResourceView(next_input_srv, SHADER_TYPE_COMPUTE, 52);
        _pipeline_state_manager.SetUnorderedAccessView(tmp_0->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
        _pipeline_state_manager.BindShader("MotionBlurCS"_id);
        _pipeline_state_manager.BindResourcesForCurrentShaders();
        d3d_context->Dispatch(std::ceil(_resolution.x / 8.0), std::ceil(_resolution.y / 8.0), 1);
        _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
        // second pass to increase sample count (https://www.gdcvault.com/play/247/CRYSIS-Next-Gen)
        _pipeline_state_manager.SetShaderResourceView(tmp_0->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 52);
        _pipeline_state_manager.SetUnorderedAccessView(tmp_1->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
        d3d_context->Dispatch(std::ceil(_resolution.x / 8.0), std::ceil(_resolution.y / 8.0), 1);
        _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);

        RenderTexture::ReleaseTemporary(mb_mask);

        next_input_srv = tmp_1->GetShaderResourceView();
    }

    // Histogram Auto-Exposure (smooth eye adaptation) & 1/16-Res Local Tonemapping luminance grid
    if (do_auto_exposure || do_local_tonemap)
    {
        ComputeAutoAndLocalExposure(d3d_context, next_input_srv, do_auto_exposure, do_local_tonemap);
    }

    // Tone mapping
    _pipeline_state_manager.SetShaderResourceView(next_input_srv, SHADER_TYPE_PIXEL, 0);
    _pipeline_state_manager.SetShaderResourceView(_curr_ae_adapted->GetShaderResourceView(), SHADER_TYPE_PIXEL, 55);
    _pipeline_state_manager.SetShaderResourceView(_local_luma_0.GetShaderResourceView(), SHADER_TYPE_PIXEL, 56);
    if (tonemap_shader_index == 0)
    {
        _pipeline_state_manager.BindShader("Tonemap0PS"_id);
    }
    else
    {
        _pipeline_state_manager.BindShader("Tonemap1PS"_id);
    }
    _pipeline_state_manager.BindResourcesForCurrentShaders();
    d3d_context->Draw(3, 0);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_PIXEL, 55);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_PIXEL, 56);
    if (do_auto_exposure)
    {
        std::swap(_prev_ae_adapted, _curr_ae_adapted);
    }

    if (w2_dof_out != nullptr)
    {
        RenderTexture::ReleaseTemporary(w2_dof_out);
    }
    if (sssss_out != nullptr)
    {
        RenderTexture::ReleaseTemporary(sssss_out);
    }
    if (heat_senses_out != nullptr)
    {
        RenderTexture::ReleaseTemporary(heat_senses_out);
    }
    if (volfog_out != nullptr)
    {
        RenderTexture::ReleaseTemporary(volfog_out);
    }
    if (ssr_out != nullptr)
    {
        RenderTexture::ReleaseTemporary(ssr_out);
    }
    if (ssilvb_out != nullptr)
    {
        RenderTexture::ReleaseTemporary(ssilvb_out);
    }
    if (local_pcss_out != nullptr)
    {
        RenderTexture::ReleaseTemporary(local_pcss_out);
    }
    RenderTexture::ReleaseTemporary(tmp_0);
    RenderTexture::ReleaseTemporary(tmp_1);
}
void PostProcessingRenderer::BuildSharedHiZPyramid(ID3D11DeviceContext* d3d_context)
{
    const UINT hw = static_cast<UINT>(max(1, _resolution.x / 2));
    const UINT hh = static_cast<UINT>(max(1, _resolution.y / 2));
    const UINT qw = static_cast<UINT>(max(1u, hw / 2));
    const UINT qh = static_cast<UINT>(max(1u, hh / 2));
    const UINT ew = static_cast<UINT>(max(1u, qw / 2));
    const UINT eh = static_cast<UINT>(max(1u, qh / 2));
    const UINT sw = static_cast<UINT>(max(1u, ew / 2));
    const UINT sh = static_cast<UINT>(max(1u, eh / 2));

    auto dispatch2d = [&](UINT w, UINT h) {
        d3d_context->Dispatch(static_cast<UINT>(std::ceil(w / 8.0)), static_cast<UINT>(std::ceil(h / 8.0)), 1);
    };

    // Build Mip0 Hi-Z + Half-Res Packed Normal/Depth/Roughness + Half-Res Previous Radiance in ONE pass!
    _pipeline_state_manager.SetUnorderedAccessView(_hiz_depth_0.GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.SetUnorderedAccessView(_half_normal_depth.GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 1);
    _pipeline_state_manager.SetUnorderedAccessView(_half_radiance.GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 2);
    _pipeline_state_manager.BindShader("HiZDepthMip0CS"_id);
    _pipeline_state_manager.BindResourcesForCurrentShaders();
    dispatch2d(hw, hh);
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 1);
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 2);

    _pipeline_state_manager.BindShader("HiZDepthDownsampleCS"_id);
    _pipeline_state_manager.BindResourcesForCurrentShaders();
    auto downsample_hiz = [&](RenderTexture& src, UINT sw_i, UINT sh_i, RenderTexture& dst, UINT dw_i, UINT dh_i) {
        _post_processing_params_cbuffer->source_texture_size = { static_cast<float>(sw_i), static_cast<float>(sh_i), 1.0f / sw_i, 1.0f / sh_i };
        _post_processing_params_cbuffer->target_texture_size = { static_cast<float>(dw_i), static_cast<float>(dh_i), 1.0f / dw_i, 1.0f / dh_i };
        _post_processing_params_cbuffer.UploadBuffer();
        _pipeline_state_manager.SetShaderResourceView(src.GetShaderResourceView(), SHADER_TYPE_COMPUTE, 50);
        _pipeline_state_manager.SetUnorderedAccessView(dst.GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
        dispatch2d(dw_i, dh_i);
        _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
        _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 50);
    };
    downsample_hiz(_hiz_depth_0, hw, hh, _hiz_depth_1, qw, qh);
    downsample_hiz(_hiz_depth_1, qw, qh, _hiz_depth_2, ew, eh);
    downsample_hiz(_hiz_depth_2, ew, eh, _hiz_depth_3, sw, sh);
}
ID3D11ShaderResourceView* PostProcessingRenderer::DrawLocalLightPcss(ID3D11DeviceContext* d3d_context, ID3D11ShaderResourceView* input_srv,
                                                                     RenderTexture* output_texture)
{
    const UINT hw = static_cast<UINT>(max(1, _resolution.x / 2));
    const UINT hh = static_cast<UINT>(max(1, _resolution.y / 2));
    auto dispatch2d = [&](UINT w, UINT h) {
        d3d_context->Dispatch(static_cast<UINT>(std::ceil(w / 8.0)), static_cast<UINT>(std::ceil(h / 8.0)), 1);
    };

    RenderTexture* pcss_half = RenderTexture::GetTemporary(
        DXGI_FORMAT_R16_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV, hw, hh);

    // Pass 1: Half-Res PCSS Contact-Hardening Local Light Shadow Raymarch using cached Hi-Z pyramid
    _pipeline_state_manager.SetShaderResourceView(_hiz_depth_0.GetShaderResourceView(), SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.SetShaderResourceView(_hiz_depth_1.GetShaderResourceView(), SHADER_TYPE_COMPUTE, 51);
    _pipeline_state_manager.SetShaderResourceView(_half_normal_depth.GetShaderResourceView(), SHADER_TYPE_COMPUTE, 52);
    _pipeline_state_manager.SetUnorderedAccessView(pcss_half->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.BindShader("LocalLightPcssCS"_id);
    _pipeline_state_manager.BindResourcesForCurrentShaders();
    dispatch2d(hw, hh);
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 51);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 52);

    // Pass 2: Full-Res Depth-Bilateral Composite
    _pipeline_state_manager.SetShaderResourceView(input_srv, SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.SetShaderResourceView(pcss_half->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 51);
    _pipeline_state_manager.SetShaderResourceView(_half_normal_depth.GetShaderResourceView(), SHADER_TYPE_COMPUTE, 52);
    _pipeline_state_manager.SetUnorderedAccessView(output_texture->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.BindShader("LocalLightPcssCompositeCS"_id);
    _pipeline_state_manager.BindResourcesForCurrentShaders();
    dispatch2d(static_cast<UINT>(_resolution.x), static_cast<UINT>(_resolution.y));
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 51);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 52);

    RenderTexture::ReleaseTemporary(pcss_half);
    return output_texture->GetShaderResourceView();
}
ID3D11ShaderResourceView* PostProcessingRenderer::DrawSsilvb(ID3D11DeviceContext* d3d_context, ID3D11ShaderResourceView* input_srv,
                                                             RenderTexture* output_texture)
{
    const UINT hw = static_cast<UINT>(max(1, _resolution.x / 2));
    const UINT hh = static_cast<UINT>(max(1, _resolution.y / 2));

    auto dispatch2d = [&](UINT w, UINT h) {
        d3d_context->Dispatch(static_cast<UINT>(std::ceil(w / 8.0)), static_cast<UINT>(std::ceil(h / 8.0)), 1);
    };

    RenderTexture* ssilvb_raw = RenderTexture::GetTemporary(
        DXGI_FORMAT_R16G16B16A16_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV, hw, hh);
    RenderTexture* ssilvb_ping = RenderTexture::GetTemporary(
        DXGI_FORMAT_R16G16B16A16_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV, hw, hh);
    RenderTexture* ssilvb_pong = RenderTexture::GetTemporary(
        DXGI_FORMAT_R16G16B16A16_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV, hw, hh);

    // Pass 1: Fast Cache-Friendly Half-Res Visibility Bitmask SSILVB Trace
    _pipeline_state_manager.SetShaderResourceView(_hiz_depth_0.GetShaderResourceView(), SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.SetShaderResourceView(_hiz_depth_1.GetShaderResourceView(), SHADER_TYPE_COMPUTE, 51);
    _pipeline_state_manager.SetShaderResourceView(_hiz_depth_2.GetShaderResourceView(), SHADER_TYPE_COMPUTE, 52);
    _pipeline_state_manager.SetShaderResourceView(_hiz_depth_3.GetShaderResourceView(), SHADER_TYPE_COMPUTE, 53);
    _pipeline_state_manager.SetShaderResourceView(_half_normal_depth.GetShaderResourceView(), SHADER_TYPE_COMPUTE, 54);
    _pipeline_state_manager.SetShaderResourceView(_half_radiance.GetShaderResourceView(), SHADER_TYPE_COMPUTE, 55);
    _pipeline_state_manager.SetUnorderedAccessView(ssilvb_raw->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.BindShader("SSILVBTraceCS"_id);
    _pipeline_state_manager.BindResourcesForCurrentShaders();
    dispatch2d(hw, hh);
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
    for (UINT slot = 50; slot <= 55; slot++)
    {
        _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, slot);
    }

    // Pass 2: SVGF Temporal Accumulation
    _pipeline_state_manager.SetShaderResourceView(ssilvb_raw->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.SetShaderResourceView(_prev_ssilvb_history->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 51);
    _pipeline_state_manager.SetShaderResourceView(_prev_ssilvb_moments->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 52);
    _pipeline_state_manager.SetUnorderedAccessView(ssilvb_ping->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.SetUnorderedAccessView(_curr_ssilvb_moments->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 1);
    _pipeline_state_manager.BindShader("SSILVBTemporalCS"_id);
    _pipeline_state_manager.BindResourcesForCurrentShaders();
    dispatch2d(hw, hh);
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 1);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 51);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 52);

    // Pass 3: Fast 3-Iteration 3x3 SVGF Edge-Avoiding A-Trous Wavelet Filter using cached _half_normal_depth
    _pipeline_state_manager.BindShader("SSILVBAtrousCS"_id);
    _pipeline_state_manager.BindResourcesForCurrentShaders();
    _pipeline_state_manager.SetShaderResourceView(_curr_ssilvb_moments->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 51);
    _pipeline_state_manager.SetShaderResourceView(_half_normal_depth.GetShaderResourceView(), SHADER_TYPE_COMPUTE, 52);

    auto run_atrous = [&](RenderTexture* src, RenderTexture* dst, float step_size) {
        _post_processing_params_cbuffer->bloom_upscale_weight_0 = step_size;
        _post_processing_params_cbuffer.UploadBuffer();
        _pipeline_state_manager.SetShaderResourceView(src->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 50);
        _pipeline_state_manager.SetUnorderedAccessView(dst->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
        dispatch2d(hw, hh);
        _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
        _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 50);
    };

    run_atrous(ssilvb_ping, _curr_ssilvb_history, 1.0f);
    run_atrous(_curr_ssilvb_history, ssilvb_pong, 2.0f);
    run_atrous(ssilvb_pong, ssilvb_ping, 4.0f);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 51);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 52);

    // Pass 4: Full-Res Joint Depth+Normal Bilateral Upsample & Physical Composite
    _pipeline_state_manager.SetShaderResourceView(input_srv, SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.SetShaderResourceView(ssilvb_ping->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 51);
    _pipeline_state_manager.SetShaderResourceView(_half_normal_depth.GetShaderResourceView(), SHADER_TYPE_COMPUTE, 52);
    _pipeline_state_manager.SetUnorderedAccessView(output_texture->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.BindShader("SSILVBCompositeCS"_id);
    _pipeline_state_manager.BindResourcesForCurrentShaders();
    dispatch2d(static_cast<UINT>(_resolution.x), static_cast<UINT>(_resolution.y));
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 51);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 52);

    std::swap(_prev_ssilvb_history, _curr_ssilvb_history);
    std::swap(_prev_ssilvb_moments, _curr_ssilvb_moments);

    RenderTexture::ReleaseTemporary(ssilvb_pong);
    RenderTexture::ReleaseTemporary(ssilvb_ping);
    RenderTexture::ReleaseTemporary(ssilvb_raw);

    return output_texture->GetShaderResourceView();
}
ID3D11ShaderResourceView* PostProcessingRenderer::DrawHiZSsr(ID3D11DeviceContext* d3d_context, ID3D11ShaderResourceView* input_srv,
                                                             RenderTexture* output_texture)
{
    const UINT hw = static_cast<UINT>(max(1, _resolution.x / 2));
    const UINT hh = static_cast<UINT>(max(1, _resolution.y / 2));
    auto dispatch2d = [&](UINT w, UINT h) {
        d3d_context->Dispatch(static_cast<UINT>(std::ceil(w / 8.0)), static_cast<UINT>(std::ceil(h / 8.0)), 1);
    };

    RenderTexture* ssr_raw = RenderTexture::GetTemporary(
        DXGI_FORMAT_R16G16B16A16_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV, hw, hh);

    // Pass 1: Half-Res Hi-Z Screen-Space Reflections Trace (skips rough/sky pixels!)
    _pipeline_state_manager.SetShaderResourceView(_hiz_depth_0.GetShaderResourceView(), SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.SetShaderResourceView(_hiz_depth_1.GetShaderResourceView(), SHADER_TYPE_COMPUTE, 51);
    _pipeline_state_manager.SetShaderResourceView(_hiz_depth_2.GetShaderResourceView(), SHADER_TYPE_COMPUTE, 52);
    _pipeline_state_manager.SetShaderResourceView(_half_normal_depth.GetShaderResourceView(), SHADER_TYPE_COMPUTE, 53);
    _pipeline_state_manager.SetShaderResourceView(_half_radiance.GetShaderResourceView(), SHADER_TYPE_COMPUTE, 54);
    _pipeline_state_manager.SetUnorderedAccessView(ssr_raw->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.BindShader("HiZSSRTraceCS"_id);
    _pipeline_state_manager.BindResourcesForCurrentShaders();
    dispatch2d(hw, hh);
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
    for (UINT slot = 50; slot <= 54; slot++)
    {
        _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, slot);
    }

    // Pass 2: Temporal Reprojection & Neighborhood Clamping (noise-free glossy reflections)
    _pipeline_state_manager.SetShaderResourceView(ssr_raw->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.SetShaderResourceView(_prev_ssr_history->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 51);
    _pipeline_state_manager.SetShaderResourceView(_half_normal_depth.GetShaderResourceView(), SHADER_TYPE_COMPUTE, 52);
    _pipeline_state_manager.SetUnorderedAccessView(_curr_ssr_history->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.BindShader("HiZSSRTemporalCS"_id);
    _pipeline_state_manager.BindResourcesForCurrentShaders();
    dispatch2d(hw, hh);
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 51);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 52);

    // Pass 3: Full-Res Fresnel Physical Composite onto HDR scene
    _pipeline_state_manager.SetShaderResourceView(input_srv, SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.SetShaderResourceView(_curr_ssr_history->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 51);
    _pipeline_state_manager.SetShaderResourceView(_half_normal_depth.GetShaderResourceView(), SHADER_TYPE_COMPUTE, 52);
    _pipeline_state_manager.SetUnorderedAccessView(output_texture->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.BindShader("HiZSSRCompositeCS"_id);
    _pipeline_state_manager.BindResourcesForCurrentShaders();
    dispatch2d(static_cast<UINT>(_resolution.x), static_cast<UINT>(_resolution.y));
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 51);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 52);

    std::swap(_prev_ssr_history, _curr_ssr_history);
    RenderTexture::ReleaseTemporary(ssr_raw);

    return output_texture->GetShaderResourceView();
}
ID3D11ShaderResourceView* PostProcessingRenderer::DrawVolumetricFog(ID3D11DeviceContext* d3d_context, ID3D11ShaderResourceView* input_srv,
                                                                    RenderTexture* output_texture)
{
    // Quarter-Res Volumetric Fog (4x faster than Half-Res, industry standard froxel resolution!)
    const UINT qw = static_cast<UINT>(max(1, _resolution.x / 4));
    const UINT qh = static_cast<UINT>(max(1, _resolution.y / 4));
    const UINT qtr_gx = static_cast<UINT>(std::ceil(qw / 8.0));
    const UINT qtr_gy = static_cast<UINT>(std::ceil(qh / 8.0));
    const UINT full_gx = static_cast<UINT>(std::ceil(_resolution.x / 8.0));
    const UINT full_gy = static_cast<UINT>(std::ceil(_resolution.y / 8.0));

    RenderTexture* volfog_raw = RenderTexture::GetTemporary(
        DXGI_FORMAT_R16G16B16A16_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV, qw, qh);

    // Pass 1: Quarter-Res Shadow-Map Raymarched Volumetric Fog & Tree God-Rays
    _pipeline_state_manager.SetUnorderedAccessView(volfog_raw->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.BindShader("VolumetricFogRaymarchCS"_id);
    _pipeline_state_manager.BindResourcesForCurrentShaders();
    d3d_context->Dispatch(qtr_gx, qtr_gy, 1);
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);

    // Pass 2: Quarter-Res Temporal Reprojection & Depth-Aware Smoothing
    _pipeline_state_manager.SetShaderResourceView(volfog_raw->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.SetShaderResourceView(_prev_volfog_history->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 51);
    _pipeline_state_manager.SetShaderResourceView(_prev_volfog_depth->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 52);
    _pipeline_state_manager.SetUnorderedAccessView(_curr_volfog_history->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.SetUnorderedAccessView(_curr_volfog_depth->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 1);
    _pipeline_state_manager.BindShader("VolumetricFogTemporalCS"_id);
    _pipeline_state_manager.BindResourcesForCurrentShaders();
    d3d_context->Dispatch(qtr_gx, qtr_gy, 1);
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 1);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 51);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 52);

    // Pass 3: Full-Res Depth-Bilateral Composite onto HDR scene
    _pipeline_state_manager.SetShaderResourceView(input_srv, SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.SetShaderResourceView(_curr_volfog_history->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 51);
    _pipeline_state_manager.SetUnorderedAccessView(output_texture->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.BindShader("VolumetricFogCompositeCS"_id);
    _pipeline_state_manager.BindResourcesForCurrentShaders();
    d3d_context->Dispatch(full_gx, full_gy, 1);
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 51);

    std::swap(_prev_volfog_history, _curr_volfog_history);
    std::swap(_prev_volfog_depth, _curr_volfog_depth);

    RenderTexture::ReleaseTemporary(volfog_raw);

    return output_texture->GetShaderResourceView();
}
ID3D11ShaderResourceView* PostProcessingRenderer::DrawHeatHazeAndSenses(ID3D11DeviceContext* d3d_context, ID3D11ShaderResourceView* input_srv,
                                                                        RenderTexture* output_texture)
{
    const UINT full_gx = static_cast<UINT>(std::ceil(_resolution.x / 8.0));
    const UINT full_gy = static_cast<UINT>(std::ceil(_resolution.y / 8.0));

    _pipeline_state_manager.SetShaderResourceView(input_srv, SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.SetUnorderedAccessView(output_texture->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.BindShader("HeatHazeAndSensesCS"_id);
    _pipeline_state_manager.BindResourcesForCurrentShaders();
    d3d_context->Dispatch(full_gx, full_gy, 1);
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 50);

    return output_texture->GetShaderResourceView();
}
void PostProcessingRenderer::ComputeAutoAndLocalExposure(ID3D11DeviceContext* d3d_context, ID3D11ShaderResourceView* hdr_srv,
                                                         bool do_auto_exposure, bool do_local_tonemap)
{
    if (do_auto_exposure)
    {
        const UINT clear_val[4] = { 0, 0, 0, 0 };
        d3d_context->ClearUnorderedAccessViewUint(_ae_histogram.GetUnorderedAccessView(), clear_val);

        const UINT qw = static_cast<UINT>(max(1, _resolution.x / 4));
        const UINT qh = static_cast<UINT>(max(1, _resolution.y / 4));
        _pipeline_state_manager.SetShaderResourceView(hdr_srv, SHADER_TYPE_COMPUTE, 50);
        _pipeline_state_manager.SetUnorderedAccessView(_ae_histogram.GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
        _pipeline_state_manager.BindShader("AutoExposureHistogramCS"_id);
        _pipeline_state_manager.BindResourcesForCurrentShaders();
        d3d_context->Dispatch(static_cast<UINT>(std::ceil(qw / 16.0)), static_cast<UINT>(std::ceil(qh / 16.0)), 1);
        _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
        _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 50);

        // Single-group smooth temporal eye adaptation (64 bins -> 1x1 adapted luminance)
        _pipeline_state_manager.SetShaderResourceView(_ae_histogram.GetShaderResourceView(), SHADER_TYPE_COMPUTE, 50);
        _pipeline_state_manager.SetShaderResourceView(_prev_ae_adapted->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 51);
        _pipeline_state_manager.SetUnorderedAccessView(_curr_ae_adapted->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
        _pipeline_state_manager.BindShader("AutoExposureAdaptCS"_id);
        _pipeline_state_manager.BindResourcesForCurrentShaders();
        d3d_context->Dispatch(1, 1, 1);
        _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
        _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 50);
        _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 51);
    }

    if (do_local_tonemap)
    {
        const UINT lw = static_cast<UINT>(max(1, _resolution.x / 16));
        const UINT lh = static_cast<UINT>(max(1, _resolution.y / 16));
        const UINT lgx = static_cast<UINT>(std::ceil(lw / 8.0));
        const UINT lgy = static_cast<UINT>(std::ceil(lh / 8.0));

        // Pass 1: 1/16 res log-luminance grid downsample (120x68 at 1080p!)
        _pipeline_state_manager.SetShaderResourceView(hdr_srv, SHADER_TYPE_COMPUTE, 50);
        _pipeline_state_manager.SetUnorderedAccessView(_local_luma_0.GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
        _pipeline_state_manager.BindShader("LocalExposureDownsampleCS"_id);
        _pipeline_state_manager.BindResourcesForCurrentShaders();
        d3d_context->Dispatch(lgx, lgy, 1);
        _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
        _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 50);

        // Pass 2 & 3: Separable wide Gaussian blur (horizontal -> vertical) for halo-free local exposure
        _pipeline_state_manager.BindShader("LocalExposureBlurCS"_id);
        _pipeline_state_manager.BindResourcesForCurrentShaders();

        _post_processing_params_cbuffer->bloom_upscale_weight_0 = 1.0f; // horizontal
        _post_processing_params_cbuffer->bloom_upscale_weight_1 = 0.0f;
        _post_processing_params_cbuffer.UploadBuffer();
        _pipeline_state_manager.SetShaderResourceView(_local_luma_0.GetShaderResourceView(), SHADER_TYPE_COMPUTE, 50);
        _pipeline_state_manager.SetUnorderedAccessView(_local_luma_1.GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
        d3d_context->Dispatch(lgx, lgy, 1);
        _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
        _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 50);

        _post_processing_params_cbuffer->bloom_upscale_weight_0 = 0.0f; // vertical
        _post_processing_params_cbuffer->bloom_upscale_weight_1 = 1.0f;
        _post_processing_params_cbuffer.UploadBuffer();
        _pipeline_state_manager.SetShaderResourceView(_local_luma_1.GetShaderResourceView(), SHADER_TYPE_COMPUTE, 50);
        _pipeline_state_manager.SetUnorderedAccessView(_local_luma_0.GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
        d3d_context->Dispatch(lgx, lgy, 1);
        _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
        _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 50);
    }
}
ID3D11ShaderResourceView* PostProcessingRenderer::DrawW2CinematicDof(ID3D11DeviceContext* d3d_context, ID3D11ShaderResourceView* input_srv,
                                                                     RenderTexture* output_texture)
{
    const UINT half_w = static_cast<UINT>(max(1, _resolution.x / 2));
    const UINT half_h = static_cast<UINT>(max(1, _resolution.y / 2));
    const UINT half_gx = static_cast<UINT>(std::ceil(half_w / 8.0));
    const UINT half_gy = static_cast<UINT>(std::ceil(half_h / 8.0));
    const UINT full_gx = static_cast<UINT>(std::ceil(_resolution.x / 8.0));
    const UINT full_gy = static_cast<UINT>(std::ceil(_resolution.y / 8.0));

    RenderTexture* half_color_coc = RenderTexture::GetTemporary(
        DXGI_FORMAT_R16G16B16A16_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV, half_w, half_h);
    RenderTexture* half_max_coc = RenderTexture::GetTemporary(
        DXGI_FORMAT_R16_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV, half_w, half_h);
    RenderTexture* half_blurred = RenderTexture::GetTemporary(
        DXGI_FORMAT_R16G16B16A16_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV, half_w, half_h);

    // Pass 1: Downsample HDR color + compute Witcher 2 CoC (gameplay or auto-focus dialogue)
    _pipeline_state_manager.SetShaderResourceView(input_srv, SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.SetUnorderedAccessView(half_color_coc->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.SetUnorderedAccessView(half_max_coc->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 1);
    _pipeline_state_manager.BindShader("W2HdrDofDownsampleCS"_id);
    _pipeline_state_manager.BindResourcesForCurrentShaders();
    d3d_context->Dispatch(half_gx, half_gy, 1);
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 1);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 50);

    // Pass 2: 49-tap circular octaweb HDR Bokeh disc blur
    _pipeline_state_manager.SetShaderResourceView(half_color_coc->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.SetShaderResourceView(half_max_coc->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 51);
    _pipeline_state_manager.SetUnorderedAccessView(half_blurred->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.BindShader("W2HdrDofBlurCS"_id);
    _pipeline_state_manager.BindResourcesForCurrentShaders();
    d3d_context->Dispatch(half_gx, half_gy, 1);
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 51);

    // Pass 3: Full-res foreground-safe composite onto HDR scene
    _pipeline_state_manager.SetShaderResourceView(input_srv, SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.SetShaderResourceView(half_blurred->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 51);
    _pipeline_state_manager.SetUnorderedAccessView(output_texture->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.BindShader("W2HdrDofCompositeCS"_id);
    _pipeline_state_manager.BindResourcesForCurrentShaders();
    d3d_context->Dispatch(full_gx, full_gy, 1);
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 51);

    RenderTexture::ReleaseTemporary(half_blurred);
    RenderTexture::ReleaseTemporary(half_max_coc);
    RenderTexture::ReleaseTemporary(half_color_coc);

    return output_texture->GetShaderResourceView();
}
ID3D11ShaderResourceView* PostProcessingRenderer::DrawSssss(ID3D11DeviceContext* d3d_context, ID3D11ShaderResourceView* input_srv,
                                                            RenderTexture* temp_horizontal, RenderTexture* output_texture)
{
    const UINT gx = static_cast<UINT>(std::ceil(_resolution.x / 8.0));
    const UINT gy = static_cast<UINT>(std::ceil(_resolution.y / 8.0));

    // Pass 1: Horizontal separable bilateral skin SSS
    _pipeline_state_manager.SetShaderResourceView(input_srv, SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.SetUnorderedAccessView(temp_horizontal->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.BindShader("SSSSSHorizontalCS"_id);
    _pipeline_state_manager.BindResourcesForCurrentShaders();
    d3d_context->Dispatch(gx, gy, 1);
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 50);

    // Pass 2: Vertical separable bilateral skin SSS
    _pipeline_state_manager.SetShaderResourceView(temp_horizontal->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.SetShaderResourceView(input_srv, SHADER_TYPE_COMPUTE, 51);
    _pipeline_state_manager.SetUnorderedAccessView(output_texture->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.BindShader("SSSSSVerticalCS"_id);
    _pipeline_state_manager.BindResourcesForCurrentShaders();
    d3d_context->Dispatch(gx, gy, 1);
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 51);

    return output_texture->GetShaderResourceView();
}
ID3D11ShaderResourceView* PostProcessingRenderer::DrawDlaa(ID3D11DeviceContext* d3d_context, ID3D11ShaderResourceView* input_srv,
                                                           float jitter_x, float jitter_y, bool is_camera_cut, float frame_time_ms)
{
    if (!NvidiaSdkManager::Get().IsDlaaAvailable())
    {
        return nullptr;
    }

    const UINT gx = static_cast<UINT>(std::ceil(_resolution.x / 8.0));
    const UINT gy = static_cast<UINT>(std::ceil(_resolution.y / 8.0));

    // Prepare full-res pixel-space motion vectors (R16G16F), R32F reversed depth, R16G16B16A16F HDR color, and R8 bias mask
    _pipeline_state_manager.SetShaderResourceView(input_srv, SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.SetUnorderedAccessView(_dlaa_velocity_buffer.GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.SetUnorderedAccessView(_dlaa_depth_buffer.GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 1);
    _pipeline_state_manager.SetUnorderedAccessView(_dlaa_input_buffer.GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 2);
    _pipeline_state_manager.SetUnorderedAccessView(_dlaa_bias_mask.GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 3);
    _pipeline_state_manager.BindShader("DLAAVelocityCS"_id);
    _pipeline_state_manager.BindResourcesForCurrentShaders();
    d3d_context->Dispatch(gx, gy, 1);

    // Unbind compute resources cleanly before NGX DX11 evaluates DLAA
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 1);
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 2);
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 3);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.RestoreOriginalPipelineState();

    // Also unbind PS slot 0 briefly so NGX has exclusive access to resources
    ID3D11ShaderResourceView* null_srv = nullptr;
    d3d_context->PSSetShaderResources(0, 1, &null_srv);

    bool ok = NvidiaSdkManager::Get().EvaluateDlaa(
        d3d_context,
        _dlaa_input_buffer.GetResource(),
        _dlaa_output_buffer.GetResource(),
        _dlaa_depth_buffer.GetResource(),
        _dlaa_velocity_buffer.GetResource(),
        _dlaa_bias_mask.GetResource(),
        _resolution.x,
        _resolution.y,
        jitter_x,
        jitter_y,
        is_camera_cut,
        frame_time_ms);

    // Restore pipeline state after NGX internal compute dispatches
    _pipeline_state_manager.RestoreOriginalPipelineState();

    if (!ok)
    {
        return nullptr;
    }

    // Post-DLAA character texture protection: preserves 100% pure DLAA on world/hair/silhouettes
    // while keeping interior armor/chainmail/skin razor-sharp during motion (matching TAA clarity!)
    _pipeline_state_manager.SetShaderResourceView(_dlaa_output_buffer.GetShaderResourceView(), SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.SetShaderResourceView(_dlaa_input_buffer.GetShaderResourceView(), SHADER_TYPE_COMPUTE, 51);
    _pipeline_state_manager.SetShaderResourceView(_dlaa_velocity_buffer.GetShaderResourceView(), SHADER_TYPE_COMPUTE, 52);
    _pipeline_state_manager.SetUnorderedAccessView(_dlaa_resolved_buffer.GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.BindShader("DLAACharacterProtectCS"_id);
    _pipeline_state_manager.BindResourcesForCurrentShaders();
    d3d_context->Dispatch(gx, gy, 1);
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 50);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 51);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 52);

    return _dlaa_resolved_buffer.GetShaderResourceView();
}
ID3D11ShaderResourceView* PostProcessingRenderer::DrawTaa(ID3D11DeviceContext* d3d_context, ID3D11ShaderResourceView* input_srv, ID3D11Buffer* tonemap_cbuffer, ID3D11ShaderResourceView* avg_luma_srv, int
                                                          tonemap_shader_index)
{
    RenderTextureDescription rt_desc;
    rt_desc.format = DXGI_FORMAT_R11G11B10_FLOAT;
    rt_desc.bind_flags = RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV;
    rt_desc.width = _resolution.x;
    rt_desc.height = _resolution.y;
    RenderTexture* temporally_super_sampled = RenderTexture::GetTemporary(rt_desc);

    // composite half res nearest velocity, character mask and depth
    _pipeline_state_manager.SetUnorderedAccessView(_half_res_depth_mask_velocity_buffers[0]->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.BindShader("CompositeVelocityCS"_id);
    _pipeline_state_manager.BindResourcesForCurrentShaders();
    d3d_context->Dispatch(std::ceil(_resolution.x * 0.5 / 8.0), std::ceil(_resolution.y * 0.5 / 8.0), 1);
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);

    rt_desc.format = DXGI_FORMAT_R16_FLOAT;
    rt_desc.bind_flags = RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV;
    rt_desc.width = _resolution.x;
    rt_desc.height = _resolution.y;
    RenderTexture* exposure_texture = RenderTexture::GetTemporary(rt_desc);

    ComPtr<ID3D11Buffer> original_cb3;
    d3d_context->CSGetConstantBuffers(3, 1, original_cb3.GetAddressOf());

    // write current frame luma and exposure
    _pipeline_state_manager.SetUnorderedAccessView(_luma_buffers[0]->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.SetUnorderedAccessView(exposure_texture->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 1);
    _pipeline_state_manager.SetShaderResourceView(input_srv, SHADER_TYPE_COMPUTE, 0);
    d3d_context->CSSetConstantBuffers(3, 1, &tonemap_cbuffer);
    _pipeline_state_manager.SetShaderResourceView(avg_luma_srv, SHADER_TYPE_COMPUTE, 1);
    if (tonemap_shader_index == 0)
    {
        _pipeline_state_manager.BindShader("StoreLuma0CS"_id);
    }
    else
    {
        _pipeline_state_manager.BindShader("StoreLuma1CS"_id);
    }
    _pipeline_state_manager.BindResourcesForCurrentShaders();
    d3d_context->Dispatch(std::ceil(_resolution.x / 8.0), std::ceil(_resolution.y / 8.0), 1);
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 1);
    d3d_context->CSSetConstantBuffers(3, 1, original_cb3.GetAddressOf());

    _pipeline_state_manager.SetShaderResourceView(exposure_texture->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 14);

    // temporal supersampling pass
    _pipeline_state_manager.SetShaderResourceView(_previous_frame_raw_hdr_buffer.GetShaderResourceView(), SHADER_TYPE_COMPUTE, 1);

    _pipeline_state_manager.SetShaderResourceView(_half_res_depth_mask_velocity_buffers[0]->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 4);
    _pipeline_state_manager.SetShaderResourceView(_half_res_depth_mask_velocity_buffers[1]->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 5);
    _pipeline_state_manager.SetShaderResourceView(_half_res_depth_mask_velocity_buffers[2]->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 6);

    _pipeline_state_manager.SetShaderResourceView(_luma_buffers[0]->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 10);
    _pipeline_state_manager.SetShaderResourceView(_luma_buffers[1]->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 11);
    _pipeline_state_manager.SetShaderResourceView(_luma_buffers[2]->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 12);
    _pipeline_state_manager.SetShaderResourceView(_luma_buffers[3]->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 13);
    _pipeline_state_manager.BindShader("TAAResolveCS"_id);
    _pipeline_state_manager.BindResourcesForCurrentShaders();
    _pipeline_state_manager.SetUnorderedAccessView(temporally_super_sampled->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
    d3d_context->Dispatch(std::ceil(_resolution.x / 8.0), std::ceil(_resolution.y / 8.0), 1);
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);

    // temporal filter CS pass
    _pipeline_state_manager.SetShaderResourceView(_history_taa_buffer->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.SetShaderResourceView(temporally_super_sampled->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 1);
    _pipeline_state_manager.SetUnorderedAccessView(_current_taa_buffer->GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.BindShader("TAATemporalFilterCS"_id);
    _pipeline_state_manager.BindResourcesForCurrentShaders();
    d3d_context->Dispatch(std::ceil(_resolution.x / 8.0), std::ceil(_resolution.y / 8.0), 1);
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.SetShaderResourceView(nullptr, SHADER_TYPE_COMPUTE, 2);

    _pipeline_state_manager.SetShaderResourceView(_current_taa_buffer->GetShaderResourceView(), SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.SetUnorderedAccessView(_taa_output_texture.GetUnorderedAccessView(), SHADER_TYPE_COMPUTE, 0);
    _pipeline_state_manager.BindShader("InverseTonemapCS"_id);
    d3d_context->Dispatch(std::ceil(_resolution.x / 8.0), std::ceil(_resolution.y / 8.0), 1);
    _pipeline_state_manager.SetUnorderedAccessView(nullptr, SHADER_TYPE_COMPUTE, 0);

    ID3D11ShaderResourceView* output_srv = _taa_output_texture.GetShaderResourceView();

    std::swap(_current_taa_buffer, _history_taa_buffer);

    auto* tmp = _luma_buffers[3];
    _luma_buffers[3] = _luma_buffers[2];
    _luma_buffers[2] = _luma_buffers[1];
    _luma_buffers[1] = _luma_buffers[0];
    _luma_buffers[0] = tmp;

    tmp = _half_res_depth_mask_velocity_buffers[2];
    _half_res_depth_mask_velocity_buffers[2] = _half_res_depth_mask_velocity_buffers[1];
    _half_res_depth_mask_velocity_buffers[1] = _half_res_depth_mask_velocity_buffers[0];
    _half_res_depth_mask_velocity_buffers[0] = tmp;

    RenderTexture::ReleaseTemporary(exposure_texture);
    RenderTexture::ReleaseTemporary(temporally_super_sampled);

    return output_srv;
}
