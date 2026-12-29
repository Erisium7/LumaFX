#include "Common.hlsli"
#include "CustomData.hlsli"

float3 Uncharted2Tonemap(float A, float B, float C, float D, float E, float F, float3 x)
{
    return ((x * (A * x + C * B) + D * E) / (x * (A * x + B) + D * F)) - E / F;
}

float3 TonemapHable(float A, float B, float C, float D, float E, float F, float3 color)
{
    float3 numerator = Uncharted2Tonemap(A, B, C, D, E, F, color);

    float3 denominator = Uncharted2Tonemap(A, B, C, D, E, F, 11.2);
    denominator = max(denominator, 0.0001);

    return numerator / denominator;
}

float3 HableTonemapWitcher(float A, float B, float C, float D, float E, float F, float3 color, float post_scale)
{
    float3 numerator = Uncharted2Tonemap(A, B, C, D, E, F, color);
    numerator = max(numerator, 0);
    numerator.rgb *= post_scale;
   
    float3 denominator = Uncharted2Tonemap(A, B, C, D, E, F, 11.2);
    denominator = max(denominator, 0.0001);
   
    return numerator / denominator;
}

static const float3 AP1_RGB2Y =
{
    0.2722287168, //AP1_2_XYZ_MAT[0][1],
	0.6740817658, //AP1_2_XYZ_MAT[1][1],
	0.0536895174, //AP1_2_XYZ_MAT[2][1]
};

float3 HableTonemapBlitz(float A, float B, float C, float D, float E, float F, float3 color, float post_scale)
{
    // highlight desaturation based on ACES tonemap
    color = lerp(dot(color, AP1_RGB2Y), color, hdr_saturation);
    return HableTonemapWitcher(A, B, C, D, E, F, color, post_scale);
}

float GetExposure(float avg_luminance, float luminance_limit_min, float luminance_limit_max, float middleGray, float luminance_limit_shape)
{
    avg_luminance = clamp(avg_luminance, luminance_limit_min, luminance_limit_max);
    avg_luminance = max(avg_luminance, 1e-4);
   
    float scaledWhitePoint = middleGray * 11.2;
   
    float luma = avg_luminance / scaledWhitePoint;   

    luma = pow(luma, luminance_limit_shape);
   
    luma = luma * scaledWhitePoint;
    float exposure = middleGray / luma;
    return exposure * exposure_scale;
}

float3 EvalLogContrastFunc(float3 color, float eps, float logMidpoint, float contrast)
{
    // source: http://filmicworlds.com/blog/minimal-color-grading-tools/
    float3 logX = log2(color + eps);
    float3 adjX = logMidpoint + (logX - logMidpoint) * contrast;
    return max(0.0f, exp2(adjX) - eps);
}

float3 SRGBToLinearExact(float3 c)
{
    c = saturate(c);
    float3 lo = c / 12.92f;
    float3 hi = pow((c + 0.055f) / 1.055f, 2.4f);
    return (c <= 0.04045f) ? lo : hi;
}

float3 AgXDefaultContrastApprox(float3 x)
{
    float3 x2 = x * x;
    float3 x4 = x2 * x2;
    return + 15.5     * x4 * x2
           - 40.14    * x4 * x
           + 31.96    * x4
           - 6.868    * x2 * x
           + 0.4298   * x2
           + 0.1191   * x
           - 0.00232;
}

float3 TonemapAgX(float3 color)
{
    // Troy Sobotka AgX with cinematic Punchy look & exact sRGB->Linear inversion for FinalColorCorrection
    static const float3x3 agx_mat = float3x3(
        0.842479062253094,  0.0784335999999992, 0.0792237451477643,
        0.0423282422610123, 0.878468636469772,  0.0791661274605434,
        0.0423756549057051, 0.0784336,          0.879142973793104);

    static const float3x3 agx_mat_inv = float3x3(
         1.19687900512017,   -0.0980208811401368, -0.0990297440797205,
        -0.0528968517574562,  1.15190312990417,   -0.0989611768448433,
        -0.0529716355144438, -0.0980434501171241,  1.15107367264116);

    const float min_ev = -12.47393f;
    const float max_ev = 4.026069f;

    // Calibrate exposure to match BlitzFX Hable mid-gray (~0.30 at x=1.0 instead of +1.05 EV overexposed!)
    color = max(color * 0.36f, 1e-6f);
    color = mul(agx_mat, color);
    color = clamp(log2(max(color, 1e-10f)), min_ev, max_ev);
    color = (color - min_ev) / (max_ev - min_ev);
    color = AgXDefaultContrastApprox(color);
    color = mul(agx_mat_inv, color);

    // Color-neutral AgX Punchy grading (preserves lighting mod palette with filmic highlight roll-off)
    color = saturate(color);
    float luma = dot(color, float3(0.2126f, 0.7152f, 0.0722f));
    color = pow(color, float3(1.15f, 1.15f, 1.15f));
    color = lerp(luma.xxx, color, 1.05f);
    return SRGBToLinearExact(color);
}

float GTChannel(float x)
{
    // Hajime Uchimura (Gran Turismo) tonemapping curve with crisp dark toe (linear output)
    const float P = 1.0f;   // max display brightness
    const float a = 1.02f;  // contrast
    const float m = 0.22f;  // linear section start
    const float l = 0.40f;  // linear section length
    const float c = 1.38f;  // black tightness
    const float b = 0.0f;   // pedestal

    float l0 = ((P - m) * l) / a;
    float S0 = m + l0;
    float S1 = m + a * l0;
    float C2 = (a * P) / (P - S1);
    float CP = -C2 / P;

    float w0 = 1.0f - smoothstep(0.0f, m, x);
    float w2 = step(m + l0, x);
    float w1 = 1.0f - w0 - w2;

    float T = m * pow(max(x / m, 0.0f), c) + b;
    float S = P - (P - S1) * exp(CP * (x - S0));
    float L = m + a * (x - m);

    return T * w0 + L * w1 + S * w2;
}

float3 TonemapGT(float3 color)
{
    // Exposure-matched to BlitzFX Hable mid-gray baseline
    color = max(color * 0.42f, 0.0f);
    float3 per_ch = float3(GTChannel(color.r), GTChannel(color.g), GTChannel(color.b));
    // Blend 20% luminance-mapped chroma retention so bright fire & sunsets keep warm hue
    float luma_in = max(Luminance(color), 1e-5f);
    float luma_out = GTChannel(luma_in);
    float3 luma_preserved = saturate(color * (luma_out / luma_in));
    return saturate(lerp(per_ch, luma_preserved, 0.18f));
}

float3 TonemapKhronosPBRNeutral(float3 color)
{
    // Official Khronos Group PBR Neutral Tone Mapper (exposure-matched to BlitzFX Hable baseline)
    const float startCompression = 0.8f - 0.04f;
    const float desaturation = 0.15f;

    color = max(color * 0.40f, 0.0f);
    float x = min(color.r, min(color.g, color.b));
    float offset = x < 0.08f ? x - 6.25f * x * x : 0.04f;
    color -= offset;

    float peak = max(color.r, max(color.g, color.b));
    if (peak < startCompression)
    {
        return color;
    }

    const float d = 1.0f - startCompression;
    float newPeak = 1.0f - d * d / (peak + d - startCompression);
    color *= newPeak / max(peak, 1e-6f);

    float g = 1.0f - 1.0f / (desaturation * (peak - newPeak) + 1.0f);
    return lerp(color, newPeak.xxx, g);
}

float3 ApplyPurkinjeEffect(float3 exposed_hdr)
{
    // Physically-based Purkinje Effect (Human Scotopic Night Vision):
    // In very dim light (caves, moonless nights), rod cells dominate -> subtle desaturation & cool silver-blue shift,
    // while bright warm torches, campfires & Igni remain vividly saturated amber-orange!
    [branch]
    if (!enable_purkinje || purkinje_strength <= 0.001f)
    {
        return exposed_hdr;
    }

    // True CIE 1951 scotopic rod spectral sensitivity weights (peaks in cyan-green, blind to deep red)
    float rod_luma = dot(max(exposed_hdr, 0.0f), float3(0.062f, 0.608f, 0.330f));
    float photo_luma = max(Luminance(exposed_hdr), 1e-5f);

    // Activates strictly in very dark pixels (below ~0.045 exposed linear luminance), zero impact in daylight or torches!
    float scotopic_w = (1.0f - smoothstep(0.004f, 0.055f, photo_luma)) * saturate(purkinje_strength * 0.72f);
    // Preserve warm firelight / glowing embers even near dark edges
    float warmth = saturate((exposed_hdr.r - exposed_hdr.b) / max(photo_luma, 0.01f) - 0.45f);
    scotopic_w *= (1.0f - warmth * 0.85f);

    float3 scotopic_col = float3(0.68f, 0.86f, 1.18f) * (rod_luma * 0.92f + photo_luma * 0.08f);
    return lerp(exposed_hdr, scotopic_col, scotopic_w);
}

float ComputeLocalTonemapExposureScale(float3 hdr_color, float global_avg_luma, float local_log_luma)
{
    // Local Tonemapping (Bilateral Local Exposure):
    // Lifts deep forest/cave shadows & compresses bright sky clouds between trees without haloing!
    if (!enable_local_tonemapping)
    {
        return 1.0f;
    }

    float global_log = log2(max(global_avg_luma, 1e-4f));
    float local_diff = clamp(local_log_luma - global_log, -2.0f, 2.0f);

    // Subtle, halo-free local exposure (never creates bright/dark rings around thin wooden beams or Geralt!)
    float shadow_lift = (local_diff < 0.0f) ? (-local_diff * saturate(local_tonemap_shadows) * 0.22f) : 0.0f;
    float hi_compress = (local_diff > 0.0f) ? (-local_diff * saturate(local_tonemap_highlights) * 0.20f) : 0.0f;

    float ev_adjust = clamp(shadow_lift + hi_compress, -0.35f, 0.35f);
    return exp2(ev_adjust);
}

float3 ApplyTonemap(float shoulder_strength, float linear_strength, float linear_angle, float toe_strength, float toe_numerator,
         float toe_denominator, float3 color, float post_scale)
{
    color = ApplyPurkinjeEffect(color);

    [branch]
    if (tonemap_mode == TONEMAP_MODE_AGX)
    {
        float3 c = lerp(dot(color, AP1_RGB2Y), color, hdr_saturation) * post_scale;
        return TonemapAgX(c);
    }
    [branch]
    if (tonemap_mode == TONEMAP_MODE_GT)
    {
        float3 c = lerp(dot(color, AP1_RGB2Y), color, hdr_saturation) * post_scale;
        return TonemapGT(c);
    }
    [branch]
    if (tonemap_mode == TONEMAP_MODE_KHRONOS_PBR_NEUTRAL)
    {
        float3 c = lerp(dot(color, AP1_RGB2Y), color, hdr_saturation) * post_scale;
        return TonemapKhronosPBRNeutral(c);
    }

    [branch]
    if (tonemap_mode == TONEMAP_MODE_BLITZFX || modify_tonemap)
    {
        color *= post_scale;
        post_scale = 1;
    }

    return HableTonemapBlitz(shoulder_strength, linear_strength, linear_angle, toe_strength, toe_numerator, toe_denominator, color, post_scale);
}

#define VIGNETTE_INTENSITY vignette_intensity
#define VIGNETTE_EXPONENT vignette_exponent
#define VIGNETTE_START_OFFSET vignette_start_offset

float GetVignetteExposureScale(in float2 uv)
{
    [branch]
    if (VIGNETTE_INTENSITY == 0)
    {
        return 1;
    }

    float x = length(uv - float2(0.5, 0.5)) / 0.70710678118;
    x *= 0.98;
    float vignette = pow(max((x - VIGNETTE_START_OFFSET) / (1 - VIGNETTE_START_OFFSET), 0), VIGNETTE_EXPONENT);
    vignette *= VIGNETTE_INTENSITY;
    return max(1 - vignette, 0);
}