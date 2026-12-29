#include "GameData.hlsli"
#include "CustomData.hlsli"
#include "GBuffer.hlsli"
#include "Common.hlsli"

Texture2D<float3> hdr_color_in : register(t50);
Texture2D<float> _responsive_aa_mask;
Texture2D<float> _hairworks_mask;

RWTexture2D<float2> dlaa_velocity_out : register(u0);
RWTexture2D<float> dlaa_depth_out : register(u1);
RWTexture2D<float4> dlaa_color_out : register(u2);
RWTexture2D<unorm float> dlaa_bias_mask_out : register(u3);

[numthreads(8, 8, 1)]
void CSMain(uint3 thread_id : SV_DispatchThreadID)
{
    uint width = (uint)screenDimensions.x;
    uint height = (uint)screenDimensions.y;
    if (thread_id.x >= width || thread_id.y >= height)
    {
        return;
    }

    int2 max_c = int2((int)width - 1, (int)height - 1);
    int2 c_pos = int2(thread_id.xy);
    int3 coord = int3(c_pos, 0);

    // 3x3 Closest-Depth Motion Vector Dilation (NVIDIA DLSS Programming Guide 3.6.2)
    // Reversed-Z: LARGER device_depth = CLOSER to camera! Keeps moving foreground edges razor-sharp.
    // IMPORTANT: Keep character vs world dilation separate so bogus camera-only character MVs NEVER
    // bleed onto adjacent background pixels around Geralt's silhouette!
    float center_depth = _g_buffer_depth.Load(coord);
    uint center_stencil = _g_buffer_stencil.Load(coord).y;
    bool center_is_char = (center_stencil & (STENCIL_BIT_CHARACTER | STENCIL_BIT_CHARACTER_HAIR_SKIN)) != 0;

    float best_depth = center_depth;
    int2 best_coord = c_pos;
    uint dilated_stencil = center_stencil;

    [unroll]
    for (int dy = -1; dy <= 1; dy++)
    {
        [unroll]
        for (int dx = -1; dx <= 1; dx++)
        {
            if (dx == 0 && dy == 0) continue;
            int2 sc = clamp(c_pos + int2(dx, dy), int2(0, 0), max_c);
            uint ns = _g_buffer_stencil.Load(int3(sc, 0)).y;
            bool n_is_char = (ns & (STENCIL_BIT_CHARACTER | STENCIL_BIT_CHARACTER_HAIR_SKIN)) != 0;
            dilated_stencil |= ns;
            // Never let a character pixel overwrite a background pixel's velocity during dilation
            if (!center_is_char && n_is_char) continue;
            float sd = _g_buffer_depth.Load(int3(sc, 0));
            if (sd > best_depth)
            {
                best_depth = sd;
                best_coord = sc;
            }
        }
    }

    float2 best_uv = ThreadIdToTexCoord((uint2)best_coord, screenDimensions.zw);
    float2 camera_velocity = ComputeTemporalReprojectionVector(best_uv, best_depth);

    float2 object_velocity = _g_buffer_velocity.Load(int3(best_coord, 0));
    bool has_obj_vel = true;
    if (object_velocity.x == 1.0 && object_velocity.y == 1.0)
    {
        object_velocity = 0.0;
        has_obj_vel = false;
    }

    // NGX DLSS/DLAA pixel-space motion vectors: previous_pixel - current_pixel
    float2 mv_pixels = (camera_velocity + object_velocity) * screenDimensions.xy;
    if (any(isnan(mv_pixels)) || any(isinf(mv_pixels)) || any(abs(mv_pixels) > screenDimensions.xy * 0.5f))
    {
        mv_pixels = 0.0;
    }

    // Bias current color mask (prevents DLAA smearing/ghosting on fine animated details like chainmail!):
    // 1. Responsive mask (particles/rain/sparks/fire/water)
    // 2. Skinned characters (chainmail, armor, face, hair) have NO per-bone motion vectors in W3 1.32!
    //    Maintain a baseline reactive bias even when camera-relative MV is tiny (breathing/idle/follow cam),
    //    and ramp aggressively to 0.90 during movement so chainmail links stay crystal sharp!
    // 3. Swaying vegetation (no wind vertex MVs) gets a light motion bias to prevent foliage ghosting.
    // 4. Unjittered camera pan protection when Witcher 3 in-game AA jitter is inactive.
    float responsive = saturate(abs(_responsive_aa_mask.Load(coord)));
    float hw_mask = saturate(_hairworks_mask.Load(coord));
    if (hw_mask > 0.05f)
    {
        // HairWorks sits in front of background depth -> mark reactive so background MVs never smear fur/hair
        responsive = 1.0f;
    }
    float mv_len = length(mv_pixels);

    bool is_char_or_skin = (dilated_stencil & (STENCIL_BIT_CHARACTER | STENCIL_BIT_CHARACTER_HAIR_SKIN)) != 0;
    float char_bias = 0.0f;
    if (is_char_or_skin)
    {
        float obj_mv_px = has_obj_vel ? length(object_velocity * screenDimensions.xy) : 0.0f;
        float motion_drive = max(mv_len, obj_mv_px * 2.0f);
        char_bias = lerp(0.55f, 1.0f, smoothstep(0.15f, 1.00f, motion_drive));
    }

    bool is_vegetation = (dilated_stencil & STENCIL_BIT_VEGETATION) != 0;
    float veg_bias = is_vegetation ? lerp(0.10f, 0.55f, smoothstep(0.50f, 4.0f, mv_len)) : 0.0f;

    bool has_jitter = (abs(dlaa_jitter_pixels.x) + abs(dlaa_jitter_pixels.y)) > 0.01f;
    float unjittered_motion_bias = has_jitter ? 0.0f : (smoothstep(1.0f, 10.0f, mv_len) * 0.65f);

    float bias_mask = saturate(max(max(responsive, char_bias), max(veg_bias, unjittered_motion_bias)));

    float3 hdr_color = SafeHdr(hdr_color_in.Load(coord));

    dlaa_velocity_out[thread_id.xy] = mv_pixels;
    dlaa_depth_out[thread_id.xy] = center_depth;
    dlaa_color_out[thread_id.xy] = float4(hdr_color, 1.0);
    dlaa_bias_mask_out[thread_id.xy] = bias_mask;
}
