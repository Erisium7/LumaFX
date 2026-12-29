#pragma once

#include <d3d11.h>
#include <cstdint>
#include <mutex>
#include <string>

#include "config.h"

struct NVSDK_NGX_Parameter;
struct NVSDK_NGX_Handle;

namespace w3
{

class NvidiaSdkManager
{
public:
    static NvidiaSdkManager& Get();

    void Initialize(ID3D11Device* d3d_device, ID3D11DeviceContext* d3d_context);
    void Terminate();
    void OnResize(int width, int height);

    // --- DLAA (DX11 NGX) ---
    bool IsDlaaAvailable() const;
    void SetDlaaPreset(int preset);
    bool EnsureDlaaFeature(ID3D11DeviceContext* d3d_context, int width, int height);
    bool EvaluateDlaa(
        ID3D11DeviceContext* d3d_context,
        ID3D11Resource* color_in,
        ID3D11Resource* color_out,
        ID3D11Resource* depth_in,
        ID3D11Resource* motion_vectors_in,
        ID3D11Resource* bias_current_color_mask,
        int width,
        int height,
        float jitter_x_pixels,
        float jitter_y_pixels,
        bool reset,
        float frame_time_ms);

    // --- NVIDIA Reflex (DX11 NVAPI) ---
    bool IsReflexAvailable() const;
    void EnsureReflexInitialized();
    void UpdateReflexConfig(int reflex_mode, int fps_limit);
    void ReflexSleepAndBeginFrame();
    void ReflexPresentStart();
    void ReflexPresentEnd();

    const std::string& GetDlaaStatusText() const { return _dlaa_status; }
    const std::string& GetReflexStatusText() const { return _reflex_status; }

private:
    NvidiaSdkManager() = default;

    void InitializeDlaa(ID3D11Device* d3d_device);
    void ReleaseDlaaFeature();
    void InitializeReflex(ID3D11Device* d3d_device);
    void SetLatencyMarker(uint32_t marker_type);

    ID3D11Device* _d3d_device = nullptr;
    ID3D11DeviceContext* _d3d_context = nullptr;
    bool _d3d_device_owned = false;
    bool _d3d_context_owned = false;

    // Synchronization for D3D11 NGX lifecycle across render/window threads
    std::recursive_mutex _ngx_mutex;

    // NGX DLAA state
    bool _ngx_initialized = false;
    bool _dlaa_supported = false;
    NVSDK_NGX_Parameter* _ngx_params = nullptr;
    NVSDK_NGX_Handle* _dlss_handle = nullptr;
    int _dlss_width = 0;
    int _dlss_height = 0;
    int _desired_dlaa_preset = DLAA_PRESET_K;
    int _created_dlaa_preset = -1;
    std::string _dlaa_status = "DLAA: Not initialized";

    // NVAPI Reflex state
    HMODULE _nvapi_module = nullptr;
    bool _reflex_available = false;
    bool _reflex_native_sleep = false;
    bool _reflex_markers_available = false;
    int _applied_reflex_mode = -1;
    int _applied_fps_limit = -1;
    uint64_t _reflex_frame_id = 1;
    ID3D11Query* _frame_sync_queries[2] = { nullptr, nullptr };
    int _frame_sync_index = 0;
    int64_t _last_frame_qpc = 0;
    int64_t _qpc_frequency = 0;
    std::string _reflex_status = "Reflex: Not initialized";
};

} // namespace w3
