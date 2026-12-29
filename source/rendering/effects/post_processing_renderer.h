#pragma once
#include "rendering/constant_buffer.h"
#include "renderer_base.h"
#include "rendering/render_texture.h"

#include "wrl/client.h"
#include "DirectXMath.h"


namespace w3
{
struct PostProcessingParams
{
    DirectX::XMFLOAT4 source_texture_size;
    DirectX::XMFLOAT4 target_texture_size;
    float bloom_upscale_weight_0;
    float bloom_upscale_weight_1;
    float pad[2];
};

class PostProcessingRenderer : public RendererBase
{
public:
    using RendererBase::RendererBase;

    void Initialize() override;
    void Terminate() override;
    void OnResize(int width, int height) override;

    void DrawRainDrops(ID3D11DeviceContext* d3d_context, UINT index_count_per_instance, UINT instance_count,
        UINT start_index_location, INT base_vertex_location, UINT start_instance_location, ID3D11RenderTargetView* responsive_aa_rtv);
    void DrawRainDropsBob(ID3D11DeviceContext* d3d_context, UINT index_count_per_instance, UINT instance_count,
        UINT start_index_location, INT base_vertex_location, UINT start_instance_location, ID3D11RenderTargetView* responsive_aa_rtv);
    void HdrPostProcess(ID3D11DeviceContext* d3d_context, bool do_motion_blur, int tonemap_shader_index, bool do_bloom, bool do_taa,
                        bool do_dlaa, bool do_sssss, bool do_w2_dof, bool do_ssilvb, bool do_hiz_ssr, bool do_local_pcss, bool do_volfog,
                        bool do_heat_haze_or_senses, bool do_auto_exposure, bool do_local_tonemap,
                        float dlaa_jitter_x, float dlaa_jitter_y, bool is_camera_cut, float frame_time_ms,
                        int ssilvb_debug_view = 0);

private:
    void BuildSharedHiZPyramid(ID3D11DeviceContext* d3d_context);
    ID3D11ShaderResourceView* DrawLocalLightPcss(ID3D11DeviceContext* d3d_context, ID3D11ShaderResourceView* input_srv,
                                                 RenderTexture* output_texture);
    ID3D11ShaderResourceView* DrawSsilvb(ID3D11DeviceContext* d3d_context, ID3D11ShaderResourceView* input_srv,
                                         RenderTexture* output_texture);
    ID3D11ShaderResourceView* DrawHiZSsr(ID3D11DeviceContext* d3d_context, ID3D11ShaderResourceView* input_srv,
                                         RenderTexture* output_texture);
    ID3D11ShaderResourceView* DrawVolumetricFog(ID3D11DeviceContext* d3d_context, ID3D11ShaderResourceView* input_srv,
                                                RenderTexture* output_texture);
    ID3D11ShaderResourceView* DrawHeatHazeAndSenses(ID3D11DeviceContext* d3d_context, ID3D11ShaderResourceView* input_srv,
                                                    RenderTexture* output_texture);
    void ComputeAutoAndLocalExposure(ID3D11DeviceContext* d3d_context, ID3D11ShaderResourceView* hdr_srv,
                                     bool do_auto_exposure, bool do_local_tonemap);
    ID3D11ShaderResourceView* DrawSssss(ID3D11DeviceContext* d3d_context, ID3D11ShaderResourceView* input_srv, RenderTexture* temp_horizontal,
                                        RenderTexture* output_texture);
    ID3D11ShaderResourceView* DrawW2CinematicDof(ID3D11DeviceContext* d3d_context, ID3D11ShaderResourceView* input_srv,
                                                 RenderTexture* output_texture);
    ID3D11ShaderResourceView* DrawDlaa(ID3D11DeviceContext* d3d_context, ID3D11ShaderResourceView* input_srv,
                                       float jitter_x, float jitter_y, bool is_camera_cut, float frame_time_ms);
    ID3D11ShaderResourceView* DrawTaa(ID3D11DeviceContext* d3d_context, ID3D11ShaderResourceView* input_srv, ID3D11Buffer* tonemap_cbuffer,
                                      ID3D11ShaderResourceView* avg_luma_srv, int tonemap_shader_index);

    ConstantBuffer<PostProcessingParams> _post_processing_params_cbuffer;

    RenderTexture _previous_frame_raw_hdr_buffer{DXGI_FORMAT_R11G11B10_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV};
    RenderTexture _taa_output_texture{ DXGI_FORMAT_R11G11B10_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };

    RenderTexture _taa_buffer_0{DXGI_FORMAT_R16G16B16A16_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV};
    RenderTexture _taa_buffer_1{DXGI_FORMAT_R16G16B16A16_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV};

    RenderTexture* _history_taa_buffer;
    RenderTexture* _current_taa_buffer;

    RenderTexture _half_res_depth_mask_velocity_buffer_0{ DXGI_FORMAT_R32G32_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };
    RenderTexture _half_res_depth_mask_velocity_buffer_1{ DXGI_FORMAT_R32G32_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };
    RenderTexture _half_res_depth_mask_velocity_buffer_2{ DXGI_FORMAT_R32G32_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };
    RenderTexture* _half_res_depth_mask_velocity_buffers[3];

    // luminance of previous frame for color weighting
    RenderTexture _luma_buffer_0{DXGI_FORMAT_R16_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV};
    RenderTexture _luma_buffer_1{DXGI_FORMAT_R16_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV};
    RenderTexture _luma_buffer_2{DXGI_FORMAT_R16_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV};
    RenderTexture _luma_buffer_3{DXGI_FORMAT_R16_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV};
    RenderTexture* _luma_buffers[4];

    RenderTexture _bloomed_scene_buffer{ DXGI_FORMAT_R11G11B10_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_RTV };

    // Native DX11 DLAA buffers
    RenderTexture _dlaa_velocity_buffer{ DXGI_FORMAT_R16G16_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };
    RenderTexture _dlaa_depth_buffer{ DXGI_FORMAT_R32_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };
    RenderTexture _dlaa_input_buffer{ DXGI_FORMAT_R16G16B16A16_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };
    RenderTexture _dlaa_output_buffer{ DXGI_FORMAT_R16G16B16A16_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };
    RenderTexture _dlaa_resolved_buffer{ DXGI_FORMAT_R16G16B16A16_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };
    RenderTexture _dlaa_bias_mask{ DXGI_FORMAT_R8_UNORM, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };

    // Shared Half-Res Geometry & Radiance Cache + Hi-Z Depth Pyramid (used by SSILVB, Hi-Z SSR, and Local Light PCSS)
    RenderTexture _hiz_depth_0{ DXGI_FORMAT_R32G32_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };
    RenderTexture _hiz_depth_1{ DXGI_FORMAT_R32G32_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };
    RenderTexture _hiz_depth_2{ DXGI_FORMAT_R32G32_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };
    RenderTexture _hiz_depth_3{ DXGI_FORMAT_R32G32_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };
    RenderTexture _half_normal_depth{ DXGI_FORMAT_R16G16B16A16_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };
    RenderTexture _half_radiance{ DXGI_FORMAT_R11G11B10_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };

    // Hi-Z Screen-Space Reflections (SSR) temporal history
    RenderTexture _ssr_history_0{ DXGI_FORMAT_R16G16B16A16_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };
    RenderTexture _ssr_history_1{ DXGI_FORMAT_R16G16B16A16_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };
    RenderTexture* _prev_ssr_history = nullptr;
    RenderTexture* _curr_ssr_history = nullptr;

    RenderTexture _ssilvb_history_0{ DXGI_FORMAT_R16G16B16A16_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };
    RenderTexture _ssilvb_history_1{ DXGI_FORMAT_R16G16B16A16_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };
    RenderTexture* _prev_ssilvb_history = nullptr;
    RenderTexture* _curr_ssilvb_history = nullptr;

    RenderTexture _ssilvb_moments_0{ DXGI_FORMAT_R16G16B16A16_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };
    RenderTexture _ssilvb_moments_1{ DXGI_FORMAT_R16G16B16A16_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };
    RenderTexture* _prev_ssilvb_moments = nullptr;
    RenderTexture* _curr_ssilvb_moments = nullptr;

    // Volumetric Fog & Tree God-Rays Quarter-Res temporal history
    RenderTexture _volfog_history_0{ DXGI_FORMAT_R16G16B16A16_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };
    RenderTexture _volfog_history_1{ DXGI_FORMAT_R16G16B16A16_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };
    RenderTexture* _prev_volfog_history = nullptr;
    RenderTexture* _curr_volfog_history = nullptr;

    RenderTexture _volfog_depth_0{ DXGI_FORMAT_R32_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };
    RenderTexture _volfog_depth_1{ DXGI_FORMAT_R32_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };
    RenderTexture* _prev_volfog_depth = nullptr;
    RenderTexture* _curr_volfog_depth = nullptr;

    // Histogram Auto-Exposure (64-bin uint histogram + 1x1 adapted luminance double buffer) & 1/16 Local Tonemap grid
    RenderTexture _ae_histogram{ DXGI_FORMAT_R32_UINT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };
    RenderTexture _ae_adapted_0{ DXGI_FORMAT_R32_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };
    RenderTexture _ae_adapted_1{ DXGI_FORMAT_R32_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };
    RenderTexture* _prev_ae_adapted = nullptr;
    RenderTexture* _curr_ae_adapted = nullptr;
    RenderTexture _local_luma_0{ DXGI_FORMAT_R16_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };
    RenderTexture _local_luma_1{ DXGI_FORMAT_R16_FLOAT, RENDER_TEXTURE_BIND_SRV | RENDER_TEXTURE_BIND_UAV };
};
}
