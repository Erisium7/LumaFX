#include "nvidia_sdk.h"

#include <windows.h>
#include <d3d11_4.h>
#include <filesystem>

#include "external/aixlog.h"

#include "nvsdk_ngx.h"
#include "nvsdk_ngx_defs.h"
#include "nvsdk_ngx_params.h"
#include "nvsdk_ngx_helpers_d3d.h"

namespace w3
{
namespace
{
// Minimal NVAPI Reflex ABI definitions (matching official NVIDIA nvapi.h)
using NvAPI_Status = int32_t;
using NvU32 = uint32_t;
using NvU64 = uint64_t;
using NvU8 = uint8_t;
using NvBool = uint8_t;

constexpr NvAPI_Status NVAPI_OK = 0;

#define W3_MAKE_NVAPI_VERSION(typeName, ver) (NvU32)(sizeof(typeName) | ((ver) << 16))

#pragma pack(push, 8)
struct NV_SET_SLEEP_MODE_PARAMS_V1
{
    NvU32  version;
    NvBool bLowLatencyMode;
    NvBool bLowLatencyBoost;
    NvU32  minimumIntervalUs;
    NvBool bUseMarkersToOptimize;
    NvBool bUseMinQueueTime;
    NvU8   rsvd[30];
};

enum NV_LATENCY_MARKER_TYPE : uint32_t
{
    NV_MARKER_SIMULATION_START = 0,
    NV_MARKER_SIMULATION_END = 1,
    NV_MARKER_RENDERSUBMIT_START = 2,
    NV_MARKER_RENDERSUBMIT_END = 3,
    NV_MARKER_PRESENT_START = 4,
    NV_MARKER_PRESENT_END = 5,
    NV_MARKER_INPUT_SAMPLE = 6,
};

struct NV_LATENCY_MARKER_PARAMS_V1
{
    NvU32  version;
    NvU64  frameID;
    NV_LATENCY_MARKER_TYPE markerType;
    NvU64  rsvd0;
    NvU8   rsvd[56];
};
#pragma pack(pop)

using PFN_NvAPI_QueryInterface = void* (__cdecl*)(NvU32 id);
using PFN_NvAPI_Initialize = NvAPI_Status(__cdecl*)();
using PFN_NvAPI_Unload = NvAPI_Status(__cdecl*)();
using PFN_NvAPI_D3D_RegisterDevice = NvAPI_Status(__cdecl*)(IUnknown* pDev);
using PFN_NvAPI_D3D_SetSleepMode = NvAPI_Status(__cdecl*)(IUnknown* pDev, NV_SET_SLEEP_MODE_PARAMS_V1* pSetSleepModeParams);
using PFN_NvAPI_D3D_Sleep = NvAPI_Status(__cdecl*)(IUnknown* pDev);
using PFN_NvAPI_D3D_SetLatencyMarker = NvAPI_Status(__cdecl*)(IUnknown* pDev, NV_LATENCY_MARKER_PARAMS_V1* pSetLatencyMarkerParams);

PFN_NvAPI_Initialize pfn_NvAPI_Initialize = nullptr;
PFN_NvAPI_Unload pfn_NvAPI_Unload = nullptr;
PFN_NvAPI_D3D_RegisterDevice pfn_NvAPI_D3D_RegisterDevice = nullptr;
PFN_NvAPI_D3D_SetSleepMode pfn_NvAPI_D3D_SetSleepMode = nullptr;
PFN_NvAPI_D3D_Sleep pfn_NvAPI_D3D_Sleep = nullptr;
PFN_NvAPI_D3D_SetLatencyMarker pfn_NvAPI_D3D_SetLatencyMarker = nullptr;

// Standard NVIDIA NGX project GUID for custom DX11 integration
constexpr const char* kBlitzFxProjectId = "a0f57b54-1daf-4934-90ae-c4035c19df04";

// ReShade COM interface ID to unwrap proxy D3D11 objects back to native Windows interfaces
constexpr GUID kReShadeIID_UnwrappedObject = { 0x7f2c9a11, 0x3b4e, 0x4d6a, { 0x81, 0x2f, 0x5e, 0x9c, 0xd3, 0x7a, 0x1b, 0x42 } };

template <typename T>
T* UnwrapProxyD3D11Object(T* obj, bool& out_owned)
{
    out_owned = false;
    if (obj == nullptr)
    {
        return nullptr;
    }
    T* current = obj;
    for (int depth = 0; depth < 8; ++depth)
    {
        T* unwrapped = nullptr;
        if (SUCCEEDED(current->QueryInterface(kReShadeIID_UnwrappedObject, reinterpret_cast<void**>(&unwrapped))) &&
            unwrapped != nullptr && unwrapped != current)
        {
            if (out_owned)
            {
                current->Release();
            }
            current = unwrapped;
            out_owned = true;
        }
        else
        {
            if (unwrapped != nullptr)
            {
                unwrapped->Release();
            }
            break;
        }
    }
    return current;
}

template <typename T>
struct ScopedUnwrappedD3D11
{
    T* ptr = nullptr;
    bool owned = false;

    explicit ScopedUnwrappedD3D11(T* obj)
    {
        ptr = UnwrapProxyD3D11Object(obj, owned);
    }
    ~ScopedUnwrappedD3D11()
    {
        if (owned && ptr != nullptr)
        {
            ptr->Release();
        }
    }
    ScopedUnwrappedD3D11(const ScopedUnwrappedD3D11&) = delete;
    ScopedUnwrappedD3D11& operator=(const ScopedUnwrappedD3D11&) = delete;
};

std::wstring GetExecutableDirectory()
{
    wchar_t exe_path[MAX_PATH] = {};
    GetModuleFileNameW(nullptr, exe_path, MAX_PATH);
    std::filesystem::path p(exe_path);
    return p.parent_path().wstring();
}
} // namespace

NvidiaSdkManager& NvidiaSdkManager::Get()
{
    static NvidiaSdkManager instance;
    return instance;
}

void NvidiaSdkManager::Initialize(ID3D11Device* d3d_device, ID3D11DeviceContext* d3d_context)
{
    _d3d_device = UnwrapProxyD3D11Object(d3d_device, _d3d_device_owned);
    _d3d_context = UnwrapProxyD3D11Object(d3d_context, _d3d_context_owned);
    if (_d3d_device_owned || _d3d_context_owned)
    {
        LOG(INFO) << "Unwrapped proxy D3D11 interface(s) for NVIDIA NGX/NVAPI compatibility (device="
                  << (_d3d_device_owned ? "unwrapped" : "native")
                  << ", context=" << (_d3d_context_owned ? "unwrapped" : "native") << ")." << std::endl;
    }

    if (_d3d_context != nullptr)
    {
        ID3D11Multithread* multithread = nullptr;
        if (SUCCEEDED(_d3d_context->QueryInterface(__uuidof(ID3D11Multithread), reinterpret_cast<void**>(&multithread))) && multithread != nullptr)
        {
            multithread->SetMultithreadProtected(TRUE);
            multithread->Release();
            LOG(INFO) << "Enabled ID3D11Multithread protection on native D3D11DeviceContext." << std::endl;
        }
    }

    InitializeDlaa(_d3d_device);
    InitializeReflex(_d3d_device);
}

void NvidiaSdkManager::Terminate()
{
    std::lock_guard<std::recursive_mutex> lock(_ngx_mutex);
    ReleaseDlaaFeature();

    if (_ngx_params != nullptr)
    {
        NVSDK_NGX_D3D11_DestroyParameters(_ngx_params);
        _ngx_params = nullptr;
    }
    if (_ngx_initialized)
    {
        NVSDK_NGX_D3D11_Shutdown1(_d3d_device);
        _ngx_initialized = false;
    }
    _dlaa_supported = false;

    if (_reflex_native_sleep && _d3d_device != nullptr && pfn_NvAPI_D3D_SetSleepMode != nullptr)
    {
        NV_SET_SLEEP_MODE_PARAMS_V1 params = {};
        params.version = W3_MAKE_NVAPI_VERSION(NV_SET_SLEEP_MODE_PARAMS_V1, 1);
        params.bLowLatencyMode = 0;
        params.bLowLatencyBoost = 0;
        pfn_NvAPI_D3D_SetSleepMode(_d3d_device, &params);
    }
    for (int i = 0; i < 2; ++i)
    {
        if (_frame_sync_queries[i] != nullptr)
        {
            _frame_sync_queries[i]->Release();
            _frame_sync_queries[i] = nullptr;
        }
    }
    if (pfn_NvAPI_Unload != nullptr)
    {
        pfn_NvAPI_Unload();
        pfn_NvAPI_Unload = nullptr;
    }
    if (_nvapi_module != nullptr)
    {
        FreeLibrary(_nvapi_module);
        _nvapi_module = nullptr;
    }
    _reflex_available = false;
    _reflex_native_sleep = false;
    _reflex_markers_available = false;
    if (_d3d_context_owned && _d3d_context != nullptr)
    {
        _d3d_context->Release();
    }
    if (_d3d_device_owned && _d3d_device != nullptr)
    {
        _d3d_device->Release();
    }
    _d3d_device_owned = false;
    _d3d_context_owned = false;
    _d3d_device = nullptr;
    _d3d_context = nullptr;
}

void NvidiaSdkManager::OnResize(int width, int height)
{
    std::lock_guard<std::recursive_mutex> lock(_ngx_mutex);
    if (width != _dlss_width || height != _dlss_height)
    {
        ReleaseDlaaFeature();
    }
}

void NvidiaSdkManager::InitializeDlaa(ID3D11Device* d3d_device)
{
    if (d3d_device == nullptr)
    {
        _dlaa_status = "DLAA: No D3D11 device";
        return;
    }

    std::wstring exe_dir = GetExecutableDirectory();
    std::wstring log_dir = exe_dir + L"\\blitz_ngx_logs";
    std::error_code ec;
    std::filesystem::create_directories(log_dir, ec);

    const wchar_t* search_paths[] = { exe_dir.c_str() };
    NVSDK_NGX_FeatureCommonInfo feature_info = {};
    feature_info.PathListInfo.Path = search_paths;
    feature_info.PathListInfo.Length = 1;
    feature_info.LoggingInfo.MinimumLoggingLevel = NVSDK_NGX_LOGGING_LEVEL_ON;
    feature_info.LoggingInfo.DisableOtherLoggingSinks = false;

    NVSDK_NGX_Result res = NVSDK_NGX_D3D11_Init_with_ProjectID(
        kBlitzFxProjectId,
        NVSDK_NGX_ENGINE_TYPE_CUSTOM,
        "1.32",
        log_dir.c_str(),
        d3d_device,
        &feature_info,
        NVSDK_NGX_Version_API);

    if (NVSDK_NGX_FAILED(res))
    {
        LOG(WARNING) << "NGX DX11 Init failed (code=0x" << std::hex << static_cast<uint32_t>(res) << std::dec << "). Falling back to TAA." << std::endl;
        _dlaa_status = "DLAA: Unavailable (fallback to TAA)";
        return;
    }

    _ngx_initialized = true;

    res = NVSDK_NGX_D3D11_GetCapabilityParameters(&_ngx_params);
    if (NVSDK_NGX_FAILED(res) || _ngx_params == nullptr)
    {
        LOG(WARNING) << "NGX GetCapabilityParameters failed (code=0x" << std::hex << static_cast<uint32_t>(res) << std::dec << ")" << std::endl;
        _dlaa_status = "DLAA: Capability query failed";
        return;
    }

    int dlss_available = 0;
    NVSDK_NGX_Result avail_res = _ngx_params->Get(NVSDK_NGX_Parameter_SuperSampling_Available, &dlss_available);
    if (NVSDK_NGX_FAILED(avail_res) || dlss_available == 0)
    {
        int needs_driver_update = 0;
        _ngx_params->Get(NVSDK_NGX_Parameter_SuperSampling_NeedsUpdatedDriver, &needs_driver_update);
        LOG(WARNING) << "NGX DLSS/DLAA not supported on this GPU/driver (needs_update=" << needs_driver_update << ")" << std::endl;
        _dlaa_status = needs_driver_update ? "DLAA: Update NVIDIA driver" : "DLAA: Unsupported GPU (fallback TAA)";
        return;
    }

    _dlaa_supported = true;
    _dlaa_status = "DLAA: Ready (NVIDIA NGX DX11)";
    LOG(INFO) << "NVIDIA NGX DX11 DLAA initialized successfully." << std::endl;
}

void NvidiaSdkManager::ReleaseDlaaFeature()
{
    if (_dlss_handle != nullptr)
    {
        NVSDK_NGX_D3D11_ReleaseFeature(_dlss_handle);
        _dlss_handle = nullptr;
    }
    _dlss_width = 0;
    _dlss_height = 0;
    _created_dlaa_preset = -1;
}

bool NvidiaSdkManager::IsDlaaAvailable() const
{
    return _ngx_initialized && _dlaa_supported && _ngx_params != nullptr;
}

void NvidiaSdkManager::SetDlaaPreset(int preset)
{
    _desired_dlaa_preset = preset;
}

bool NvidiaSdkManager::EnsureDlaaFeature(ID3D11DeviceContext* d3d_context, int width, int height)
{
    std::lock_guard<std::recursive_mutex> lock(_ngx_mutex);
    ScopedUnwrappedD3D11<ID3D11DeviceContext> native_ctx(d3d_context);
    if (!IsDlaaAvailable() || native_ctx.ptr == nullptr || width < 32 || height < 32)
    {
        return false;
    }
    if (_dlss_handle != nullptr && _dlss_width == width && _dlss_height == height && _created_dlaa_preset == _desired_dlaa_preset)
    {
        return true;
    }

    ReleaseDlaaFeature();

    unsigned int ngx_preset = NVSDK_NGX_DLSS_Hint_Render_Preset_K;
    const char* preset_label = "K";
    switch (_desired_dlaa_preset)
    {
    case DLAA_PRESET_DEFAULT: ngx_preset = NVSDK_NGX_DLSS_Hint_Render_Preset_Default; preset_label = "Default"; break;
    case DLAA_PRESET_J:       ngx_preset = NVSDK_NGX_DLSS_Hint_Render_Preset_J;       preset_label = "J"; break;
    case DLAA_PRESET_K:       ngx_preset = NVSDK_NGX_DLSS_Hint_Render_Preset_K;       preset_label = "K"; break;
    case DLAA_PRESET_L:       ngx_preset = NVSDK_NGX_DLSS_Hint_Render_Preset_L;       preset_label = "L"; break;
    case DLAA_PRESET_M:       ngx_preset = NVSDK_NGX_DLSS_Hint_Render_Preset_M;       preset_label = "M"; break;
    default:                  ngx_preset = NVSDK_NGX_DLSS_Hint_Render_Preset_K;       preset_label = "K"; break;
    }

    // Set preset hint on all relevant keys so NGX 310.9.x picks the requested Transformer preset cleanly
    NVSDK_NGX_Parameter_SetUI(_ngx_params, NVSDK_NGX_Parameter_DLSS_Hint_Render_Preset_DLAA, ngx_preset);
    NVSDK_NGX_Parameter_SetUI(_ngx_params, NVSDK_NGX_Parameter_DLSS_Hint_Render_Preset_Quality, ngx_preset);

    NVSDK_NGX_DLSS_Create_Params create_params = {};
    create_params.Feature.InWidth = static_cast<unsigned int>(width);
    create_params.Feature.InHeight = static_cast<unsigned int>(height);
    create_params.Feature.InTargetWidth = static_cast<unsigned int>(width);
    create_params.Feature.InTargetHeight = static_cast<unsigned int>(height);
    create_params.Feature.InPerfQualityValue = NVSDK_NGX_PerfQuality_Value_DLAA;
    // Motion vector buffer is FULL resolution (1:1 DLAA), so do NOT set MVLowRes!
    create_params.InFeatureCreateFlags =
        NVSDK_NGX_DLSS_Feature_Flags_IsHDR |
        NVSDK_NGX_DLSS_Feature_Flags_DepthInverted |
        NVSDK_NGX_DLSS_Feature_Flags_AutoExposure;
    create_params.InEnableOutputSubrects = false;

    LOG(INFO) << "Calling NGX_D3D11_CREATE_DLSS_EXT for " << width << "x" << height
              << " Preset " << preset_label << " on tid=" << GetCurrentThreadId() << std::endl;
    NVSDK_NGX_Result res = NGX_D3D11_CREATE_DLSS_EXT(native_ctx.ptr, &_dlss_handle, _ngx_params, &create_params);
    LOG(INFO) << "NGX_D3D11_CREATE_DLSS_EXT returned 0x" << std::hex << static_cast<uint32_t>(res)
              << std::dec << " handle=" << _dlss_handle << " on tid=" << GetCurrentThreadId() << std::endl;
    if (NVSDK_NGX_FAILED(res) || _dlss_handle == nullptr)
    {
        LOG(WARNING) << "NGX_D3D11_CREATE_DLSS_EXT failed for " << width << "x" << height
                     << " Preset " << preset_label
                     << " (code=0x" << std::hex << static_cast<uint32_t>(res) << std::dec << ")" << std::endl;
        _dlaa_supported = false;
        _dlaa_status = "DLAA: Feature creation failed (fallback TAA)";
        return false;
    }

    _dlss_width = width;
    _dlss_height = height;
    _created_dlaa_preset = _desired_dlaa_preset;
    _dlaa_status = std::string("DLAA: Active (") + std::to_string(width) + "x" + std::to_string(height) + " Preset " + preset_label + ")";
    LOG(INFO) << "Created NGX DX11 DLAA feature for " << width << "x" << height << " using Preset " << preset_label << std::endl;
    return true;
}

bool NvidiaSdkManager::EvaluateDlaa(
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
    float frame_time_ms)
{
    std::lock_guard<std::recursive_mutex> lock(_ngx_mutex);
    ScopedUnwrappedD3D11<ID3D11DeviceContext> native_ctx(d3d_context);
    if (!EnsureDlaaFeature(native_ctx.ptr, width, height))
    {
        return false;
    }
    if (color_in == nullptr || color_out == nullptr || depth_in == nullptr || motion_vectors_in == nullptr)
    {
        return false;
    }

    NVSDK_NGX_D3D11_DLSS_Eval_Params eval_params = {};
    eval_params.Feature.pInColor = color_in;
    eval_params.Feature.pInOutput = color_out;
    eval_params.Feature.InSharpness = 0.0f;
    eval_params.pInDepth = depth_in;
    eval_params.pInMotionVectors = motion_vectors_in;
    eval_params.pInBiasCurrentColorMask = bias_current_color_mask;
    eval_params.InJitterOffsetX = jitter_x_pixels;
    eval_params.InJitterOffsetY = jitter_y_pixels;
    eval_params.InRenderSubrectDimensions.Width = static_cast<unsigned int>(width);
    eval_params.InRenderSubrectDimensions.Height = static_cast<unsigned int>(height);
    eval_params.InReset = reset ? 1 : 0;
    eval_params.InMVScaleX = 1.0f;
    eval_params.InMVScaleY = 1.0f;
    eval_params.InPreExposure = 1.0f;
    eval_params.InExposureScale = 1.0f;
    eval_params.InFrameTimeDeltaInMsec = frame_time_ms > 0.1f ? frame_time_ms : 16.666f;

    NVSDK_NGX_Result res = NGX_D3D11_EVALUATE_DLSS_EXT(native_ctx.ptr, _dlss_handle, _ngx_params, &eval_params);
    if (NVSDK_NGX_FAILED(res))
    {
        LOG(WARNING) << "NGX_D3D11_EVALUATE_DLSS_EXT failed (code=0x" << std::hex << static_cast<uint32_t>(res) << std::dec << ")" << std::endl;
        return false;
    }
    return true;
}

void NvidiaSdkManager::InitializeReflex(ID3D11Device* d3d_device)
{
    if (d3d_device == nullptr)
    {
        _reflex_status = "Reflex: No D3D11 device";
        return;
    }

    LARGE_INTEGER freq = {};
    QueryPerformanceFrequency(&freq);
    _qpc_frequency = freq.QuadPart;

    // Create 2 event queries for zero-overhead DX11 low-latency queue synchronization fallback
    D3D11_QUERY_DESC qd = {};
    qd.Query = D3D11_QUERY_EVENT;
    for (int i = 0; i < 2; ++i)
    {
        d3d_device->CreateQuery(&qd, &_frame_sync_queries[i]);
    }

    _nvapi_module = LoadLibraryA("nvapi64.dll");
    if (_nvapi_module == nullptr)
    {
        _reflex_available = true;
        _reflex_native_sleep = false;
        _reflex_markers_available = false;
        _reflex_status = "Reflex: DX11 Low-Latency Queue Mode";
        LOG(INFO) << "NVIDIA Reflex: nvapi64.dll not found; using DX11 Low-Latency Queue sync." << std::endl;
        return;
    }

    auto query_interface = reinterpret_cast<PFN_NvAPI_QueryInterface>(GetProcAddress(_nvapi_module, "nvapi_QueryInterface"));
    if (query_interface != nullptr)
    {
        pfn_NvAPI_Initialize = reinterpret_cast<PFN_NvAPI_Initialize>(query_interface(0x0150E828));
        pfn_NvAPI_Unload = reinterpret_cast<PFN_NvAPI_Unload>(query_interface(0xD22BDD7E));
        pfn_NvAPI_D3D_RegisterDevice = reinterpret_cast<PFN_NvAPI_D3D_RegisterDevice>(query_interface(0x8C02C4D0));
        pfn_NvAPI_D3D_SetSleepMode = reinterpret_cast<PFN_NvAPI_D3D_SetSleepMode>(query_interface(0xAC1CA9E0));
        pfn_NvAPI_D3D_Sleep = reinterpret_cast<PFN_NvAPI_D3D_Sleep>(query_interface(0x852CD1D2));
        pfn_NvAPI_D3D_SetLatencyMarker = reinterpret_cast<PFN_NvAPI_D3D_SetLatencyMarker>(query_interface(0xD9984C05));
    }

    if (pfn_NvAPI_Initialize != nullptr && pfn_NvAPI_Initialize() == NVAPI_OK)
    {
        if (pfn_NvAPI_D3D_RegisterDevice != nullptr)
        {
            pfn_NvAPI_D3D_RegisterDevice(d3d_device);
        }

        if (pfn_NvAPI_D3D_SetLatencyMarker != nullptr)
        {
            NV_LATENCY_MARKER_PARAMS_V1 mp = {};
            mp.version = W3_MAKE_NVAPI_VERSION(NV_LATENCY_MARKER_PARAMS_V1, 1);
            mp.frameID = 0;
            mp.markerType = NV_MARKER_SIMULATION_START;
            if (pfn_NvAPI_D3D_SetLatencyMarker(d3d_device, &mp) == NVAPI_OK)
            {
                _reflex_markers_available = true;
            }
        }

        if (pfn_NvAPI_D3D_SetSleepMode != nullptr && pfn_NvAPI_D3D_Sleep != nullptr)
        {
            NV_SET_SLEEP_MODE_PARAMS_V1 probe = {};
            probe.version = W3_MAKE_NVAPI_VERSION(NV_SET_SLEEP_MODE_PARAMS_V1, 1);
            probe.bLowLatencyMode = 0;
            probe.bLowLatencyBoost = 0;
            probe.minimumIntervalUs = 0;
            probe.bUseMarkersToOptimize = 0;
            probe.bUseMinQueueTime = 0;
            if (pfn_NvAPI_D3D_SetSleepMode(d3d_device, &probe) == NVAPI_OK)
            {
                _reflex_native_sleep = true;
            }
        }
    }

    _reflex_available = true;
    _applied_reflex_mode = -1;
    _applied_fps_limit = -1;

    if (_reflex_native_sleep)
    {
        _reflex_status = "Reflex: Ready (NVAPI Native)";
        LOG(INFO) << "NVIDIA Reflex DX11 native sleep + markers initialized successfully." << std::endl;
    }
    else if (_reflex_markers_available)
    {
        _reflex_status = "Reflex: Ready (NVAPI Markers + DX11 Low-Latency)";
        LOG(INFO) << "NVIDIA Reflex DX11 initialized (NVAPI Markers + DXGI Low-Latency Queue Sync)." << std::endl;
    }
    else
    {
        _reflex_status = "Reflex: Ready (DX11 Low-Latency Queue)";
        LOG(INFO) << "NVIDIA Reflex DX11 initialized (DXGI Low-Latency Queue Sync)." << std::endl;
    }
}

void NvidiaSdkManager::EnsureReflexInitialized()
{
    // If native SetSleepMode was not yet ready at device creation, probe once after swapchain attach
    static bool retried_after_present = false;
    if (_reflex_native_sleep || retried_after_present || _d3d_device == nullptr || pfn_NvAPI_D3D_SetSleepMode == nullptr)
    {
        return;
    }
    retried_after_present = true;

    NV_SET_SLEEP_MODE_PARAMS_V1 probe = {};
    probe.version = W3_MAKE_NVAPI_VERSION(NV_SET_SLEEP_MODE_PARAMS_V1, 1);
    probe.bLowLatencyMode = 1;
    probe.bLowLatencyBoost = 0;
    probe.minimumIntervalUs = 0;
    probe.bUseMarkersToOptimize = _reflex_markers_available ? 1 : 0;
    probe.bUseMinQueueTime = 0;

    if (pfn_NvAPI_D3D_SetSleepMode(_d3d_device, &probe) == NVAPI_OK)
    {
        _reflex_native_sleep = true;
        _applied_reflex_mode = -1;
        _applied_fps_limit = -1;
        LOG(INFO) << "NVIDIA Reflex DX11 native sleep activated after swapchain attach." << std::endl;
    }
}

bool NvidiaSdkManager::IsReflexAvailable() const
{
    return _reflex_available;
}

void NvidiaSdkManager::UpdateReflexConfig(int reflex_mode, int fps_limit)
{
    if (!_reflex_available || _d3d_device == nullptr)
    {
        return;
    }
    if (reflex_mode == _applied_reflex_mode && fps_limit == _applied_fps_limit)
    {
        return;
    }

    // Set DXGI Maximum Frame Latency (1 for Reflex On / On+Boost, 3 for Off)
    IDXGIDevice1* dxgi_device = nullptr;
    if (SUCCEEDED(_d3d_device->QueryInterface(__uuidof(IDXGIDevice1), reinterpret_cast<void**>(&dxgi_device))) && dxgi_device != nullptr)
    {
        dxgi_device->SetMaximumFrameLatency(reflex_mode != REFLEX_MODE_OFF ? 1u : 3u);
        dxgi_device->Release();
    }

    if (_reflex_native_sleep && pfn_NvAPI_D3D_SetSleepMode != nullptr)
    {
        NV_SET_SLEEP_MODE_PARAMS_V1 params = {};
        params.version = W3_MAKE_NVAPI_VERSION(NV_SET_SLEEP_MODE_PARAMS_V1, 1);
        params.bLowLatencyMode = (reflex_mode != REFLEX_MODE_OFF) ? 1 : 0;
        params.bLowLatencyBoost = (reflex_mode == REFLEX_MODE_ON_BOOST) ? 1 : 0;
        params.minimumIntervalUs = (fps_limit > 0) ? static_cast<NvU32>(1000000 / fps_limit) : 0;
        params.bUseMarkersToOptimize = (reflex_mode != REFLEX_MODE_OFF && _reflex_markers_available) ? 1 : 0;
        params.bUseMinQueueTime = 0;
        pfn_NvAPI_D3D_SetSleepMode(_d3d_device, &params);
    }

    _applied_reflex_mode = reflex_mode;
    _applied_fps_limit = fps_limit;

    const char* backend = _reflex_native_sleep ? "NVAPI Native" : (_reflex_markers_available ? "NVAPI + DX11 Queue=1" : "DX11 Queue=1");
    if (reflex_mode == REFLEX_MODE_OFF)
    {
        _reflex_status = "Reflex: Off";
    }
    else if (reflex_mode == REFLEX_MODE_ON)
    {
        _reflex_status = std::string("Reflex: Active (On - ") + backend + ")";
    }
    else
    {
        _reflex_status = std::string("Reflex: Active (On+Boost - ") + backend + ")";
    }
}

void NvidiaSdkManager::SetLatencyMarker(uint32_t marker_type)
{
    if (!_reflex_markers_available || _applied_reflex_mode == REFLEX_MODE_OFF || _d3d_device == nullptr || pfn_NvAPI_D3D_SetLatencyMarker == nullptr)
    {
        return;
    }

    NV_LATENCY_MARKER_PARAMS_V1 params = {};
    params.version = W3_MAKE_NVAPI_VERSION(NV_LATENCY_MARKER_PARAMS_V1, 1);
    params.frameID = _reflex_frame_id;
    params.markerType = static_cast<NV_LATENCY_MARKER_TYPE>(marker_type);
    pfn_NvAPI_D3D_SetLatencyMarker(_d3d_device, &params);
}

void NvidiaSdkManager::ReflexSleepAndBeginFrame()
{
    if (!_reflex_available || _d3d_device == nullptr)
    {
        return;
    }

    if (_reflex_native_sleep && pfn_NvAPI_D3D_Sleep != nullptr)
    {
        if (_applied_reflex_mode != REFLEX_MODE_OFF || _applied_fps_limit > 0)
        {
            pfn_NvAPI_D3D_Sleep(_d3d_device);
        }
    }
    else
    {
        // Hybrid DX11 Low-Latency: drain previous frame GPU fence so CPU never outruns GPU queue
        if (_applied_reflex_mode != REFLEX_MODE_OFF && _d3d_context != nullptr && _frame_sync_queries[0] != nullptr && _frame_sync_queries[1] != nullptr)
        {
            ID3D11Query* current_q = _frame_sync_queries[_frame_sync_index];
            ID3D11Query* prev_q = _frame_sync_queries[1 - _frame_sync_index];
            _d3d_context->End(current_q);
            _frame_sync_index = 1 - _frame_sync_index;

            if (_reflex_frame_id > 2)
            {
                BOOL finished = FALSE;
                const bool boost = (_applied_reflex_mode == REFLEX_MODE_ON_BOOST);
                int spins = 0;
                while (_d3d_context->GetData(prev_q, &finished, sizeof(finished), 0) == S_FALSE && spins < 5000)
                {
                    if (!boost && (spins & 7) == 7)
                    {
                        SwitchToThread();
                    }
                    else
                    {
                        YieldProcessor();
                    }
                    ++spins;
                }
            }
        }

        // Microsecond-accurate FPS limiter when reflex_fps_limit > 0
        if (_applied_fps_limit > 0 && _qpc_frequency > 0)
        {
            const int64_t target_ticks = _qpc_frequency / _applied_fps_limit;
            LARGE_INTEGER now = {};
            QueryPerformanceCounter(&now);
            if (_last_frame_qpc > 0)
            {
                const int64_t deadline = _last_frame_qpc + target_ticks;
                while (now.QuadPart < deadline)
                {
                    const int64_t remain_ms = ((deadline - now.QuadPart) * 1000) / _qpc_frequency;
                    if (remain_ms > 2)
                    {
                        Sleep(1);
                    }
                    else
                    {
                        YieldProcessor();
                    }
                    QueryPerformanceCounter(&now);
                }
            }
            _last_frame_qpc = now.QuadPart;
        }
        else
        {
            _last_frame_qpc = 0;
        }
    }

    _reflex_frame_id++;
    SetLatencyMarker(NV_MARKER_SIMULATION_START);
    SetLatencyMarker(NV_MARKER_INPUT_SAMPLE);
    SetLatencyMarker(NV_MARKER_RENDERSUBMIT_START);
}

void NvidiaSdkManager::ReflexPresentStart()
{
    SetLatencyMarker(NV_MARKER_RENDERSUBMIT_END);
    SetLatencyMarker(NV_MARKER_PRESENT_START);
}

void NvidiaSdkManager::ReflexPresentEnd()
{
    SetLatencyMarker(NV_MARKER_PRESENT_END);
    SetLatencyMarker(NV_MARKER_SIMULATION_END);
}

} // namespace w3
