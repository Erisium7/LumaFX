#include "GameData.hlsli"
#include "CustomData.hlsli"
#include "Common.hlsli"
#include "Noise.hlsli"

// Adaptive Witcher 2 Circular Bokeh Disc Kernel:
// - Fast 25-tap kernel for subtle distant gameplay horizon DoF (2x faster!)
// - Full 49-tap creamy octaweb disc for dialogues & cutscenes!
#define W2_DOF_SAMPLE_COUNT 49
static const float3 w2_disc_kernel[W2_DOF_SAMPLE_COUNT] =
{
    float3(0, 0, 0.0),
    float3(0.333333, 0, 0.33), float3(0.235702, 0.235702, 0.33), float3(0, 0.333333, 0.33), float3(-0.235702, 0.235702, 0.33),
    float3(-0.333333, 0, 0.33), float3(-0.235702, -0.235702, 0.33), float3(0, -0.333333, 0.33), float3(0.235702, -0.235702, 0.33),
    float3(0.666667, 0, 0.67), float3(0.61592, 0.255122, 0.67), float3(0.471404, 0.471405, 0.67), float3(0.255122, 0.61592, 0.67),
    float3(0, 0.666667, 0.67), float3(-0.255122, 0.61592, 0.67), float3(-0.471405, 0.471404, 0.67), float3(-0.61592, 0.255122, 0.67),
    float3(-0.666667, 0, 0.67), float3(-0.61592, -0.255123, 0.67), float3(-0.471404, -0.471405, 0.67), float3(-0.255122, -0.61592, 0.67),
    float3(0, -0.666667, 0.67), float3(0.255123, -0.61592, 0.67), float3(0.471405, -0.471404, 0.67), float3(0.61592, -0.255122, 0.67),
    float3(1, 0, 1.0), float3(0.965926, 0.258819, 1.0), float3(0.866025, 0.5, 1.0), float3(0.707107, 0.707107, 1.0),
    float3(0.5, 0.866025, 1.0), float3(0.258819, 0.965926, 1.0), float3(0, 1, 1.0), float3(-0.258819, 0.965926, 1.0),
    float3(-0.5, 0.866025, 1.0), float3(-0.707107, 0.707107, 1.0), float3(-0.866026, 0.5, 1.0), float3(-0.965926, 0.258819, 1.0),
    float3(-1, 0, 1.0), float3(-0.965926, -0.258819, 1.0), float3(-0.866025, -0.5, 1.0), float3(-0.707106, -0.707107, 1.0),
    float3(-0.5, -0.866026, 1.0), float3(-0.258819, -0.965926, 1.0), float3(0, -1, 1.0), float3(0.25882, -0.965926, 1.0),
    float3(0.5, -0.866025, 1.0), float3(0.707107, -0.707106, 1.0), float3(0.866026, -0.499999, 1.0), float3(0.965926, -0.258818, 1.0)
};

Texture2D<float4> half_color_coc_in : register(t50);
Texture2D<float> half_max_coc_in : register(t51);
RWTexture2D<float4> half_blurred_out : register(u0);

SamplerState _linear_sampler;

[numthreads(8, 8, 1)]
void CSMain(uint3 thread_id : SV_DispatchThreadID)
{
    uint half_w = max(1u, (uint)screenDimensions.x >> 1);
    uint half_h = max(1u, (uint)screenDimensions.y >> 1);
    if (thread_id.x >= half_w || thread_id.y >= half_h)
    {
        return;
    }

    float max_coc = half_max_coc_in.Load(int3(thread_id.xy, 0));
    [branch]
    if (max_coc <= 0.002f)
    {
        half_blurred_out[thread_id.xy] = 0.0f;
        return;
    }

    bool is_cinema = (is_cutscene && enable_w2_dialogue_dof);
    float intensity = is_cinema ? w2_dialogue_dof_intensity : gameplay_dof_intensity;
    // Tasteful cinematic bokeh blur radius (gentle separation, never smeared soup!)
    float blur_radius = max_coc * intensity * w2_dof_creamy_strength * 0.0085f;
    [branch]
    if (blur_radius < 0.0005f)
    {
        half_blurred_out[thread_id.xy] = half_color_coc_in.Load(int3(thread_id.xy, 0));
        return;
    }
    float aspect_ratio = screenDimensions.y * screenDimensions.z;
    float2 center_uv = ThreadIdToTexCoord(thread_id.xy, float2(1.0f / (float)half_w, 1.0f / (float)half_h));

    float angle = InterleavedGradientNoise(float2(thread_id.xy)) * (PI_2 / 24.0f);
    float s_ang, c_ang;
    sincos(angle, s_ang, c_ang);
    float2x2 rot = float2x2(c_ang, -s_ang, s_ang, c_ang);

    // Use 25-tap kernel in subtle distant gameplay mode (2x faster!), full 49-tap octaweb in cutscenes/strong DoF
    int sample_count = (is_cinema || intensity > 0.35f) ? W2_DOF_SAMPLE_COUNT : 25;
    float rad_norm = (sample_count == 25) ? 1.49f : 1.0f;

    float3 color_sum = 0.0f;
    float weight_sum = 0.0f;

    [loop]
    for (int i = 0; i < sample_count; i++)
    {
        float2 tap = mul(rot, w2_disc_kernel[i].xy * rad_norm);
        float ring_r = saturate(w2_disc_kernel[i].z * rad_norm);

        float2 offset = tap * blur_radius;
        offset.x *= aspect_ratio;
        float2 uv = saturate(center_uv + offset);

        float4 s = half_color_coc_in.SampleLevel(_linear_sampler, uv, 0);
        if (s.a <= 0.001f)
        {
            continue;
        }
        float3 unpremul = s.rgb / max(s.a, 0.001f);

        float luma = Luminance(unpremul);
        float highlight_energy = smoothstep(0.55f, 3.8f, luma);
        float aperture_rim = lerp(1.0f, 0.85f + 0.35f * ring_r * ring_r, highlight_energy);
        float highlight_boost = (1.0f + w2_dof_bokeh_boost * highlight_energy) * aperture_rim;
        float w = s.a * highlight_boost;

        color_sum += unpremul * w;
        weight_sum += w;
    }

    float center_coc = half_color_coc_in.Load(int3(thread_id.xy, 0)).a;
    float3 out_col = (weight_sum > 0.001f) ? (color_sum / weight_sum) : 0.0f;
    half_blurred_out[thread_id.xy] = float4(out_col, center_coc);
}
