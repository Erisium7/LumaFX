#include "GameData.hlsli"
#include "Common.hlsli"
#include "Noise.hlsli"
#include "ShadowCommon.hlsli"
#include "GBuffer.hlsli"

Texture2D<float> cascade_shadow_mask : register(t42);
Texture2D<float2> packed_ss_shadow_data : register(t43);

void UnpackNormalOpacity(in float packed, out float3 normal, out float opacity)
{
    uint packed_int = asuint(packed);

    uint opacity_int = packed_int & 255;
    opacity = opacity_int / 255.0f;

    uint3 normal_int = (packed_int >> uint3(8, 16, 24)) & 255;
    normal = normal_int / 255.0f;

    normal = DecompressGBufferNormal(normal);
}

SamplerState _point_border_sampler;

#define STEPS 12
#define THICKNESS_DEPTH_SCALE 0.008 

float ScreenSpaceShadows(float3 world_position, float noise_01, bool is_tree_sprite, float max_object_thickness, float bias_scale, float lighting, bool do_nms)
{
    // Compute ray step
    float3 ray_dir = directional_light_direction.xyz * 0.05; // scaled to prevent ray end from being in front of the near clipping plane
    // TODO: fix cutscene shadow flickering here?

    float4 ray_pos_clip = mul(view_projection_matrix, float4(world_position, 1));
    float4 ray_end_clip = mul(view_projection_matrix, float4(world_position + ray_dir, 1));

    float3 ray_pos_ndc = ray_pos_clip.xyz / ray_pos_clip.w;
    ray_pos_ndc.xy = ray_pos_ndc.xy * float2(0.5, -0.5) + 0.5;
    float3 ray_end_ndc = ray_end_clip.xyz / ray_end_clip.w;
    ray_end_ndc.xy = ray_end_ndc.xy * float2(0.5, -0.5) + 0.5;
    float3 ray_step_ndc = ray_end_ndc - ray_pos_ndc;

    // unify length in screen space
    float length_uv = max(length(ray_step_ndc.xy), 0.0001);

    const float pixels_per_step = 6;

    float resolution_scale = screenDimensions.y / 1920.0f;
    ray_step_ndc = (ray_step_ndc / length_uv) * screenDimensions.z * pixels_per_step * resolution_scale;

    float rotations[] = { 60.f, 300.f, 180.f, 240.f, 120.f, 0.f };
    //float rotation_01 = rotations[frame_counter % 6] * (1.0 / 360.0f);
    //float noise = frac(noise_01 + rotation_01);
    float noise = noise_01;

    float offset = noise;
    offset += is_tree_sprite ? -0.5 : 0.5;
    ray_pos_ndc += ray_step_ndc * offset;
   
    float bias = is_tree_sprite ? 0.0005 : 0.003;
    bias *= bias_scale;

    float max_light_amount = 0;
    float min_slope = 1;
    float nms_dot_sum = lighting;
    float step_growth = (enable_long_range_sss && !is_tree_sprite) ? 1.18f : 1.0f;
    float3 cur_step = ray_step_ndc;
    [unroll]
    for (uint i = 0; i < STEPS; i++)
    {
        float2 ray_uv = ray_pos_ndc.xy;
        if (any(ray_uv <= 0.001f) || any(ray_uv >= 0.999f))
        {
            break;
        }

        // Compute the difference between the ray's and the camera's depth
        float2 packed_data = packed_ss_shadow_data.SampleLevel(_point_border_sampler, ray_uv, 0);
        float scene_depth = packed_data.x;

        float3 normal;
        float opacity;
        UnpackNormalOpacity(packed_data.y, normal, opacity);

        float ray_depth = DeviceToSceneDepth(ray_pos_ndc.z);

        ray_depth -= ray_depth * bias;

        if (i < 8 && abs(ray_depth - scene_depth) < 0.1)
        {
            nms_dot_sum += dot(directional_light_direction.xyz, normal);
            if (nms_dot_sum < 0)
            {
                min_slope = 0;
            }
        }        

        float depth_delta = ray_depth - scene_depth;

        float long_range_thick = (enable_long_range_sss && i >= 6) ? (max_object_thickness * 1.45f) : max_object_thickness;
        float object_thickness = min(0.04f + ray_depth * THICKNESS_DEPTH_SCALE, long_range_thick);
        float shadow_hardness = (i >= 6) ? 220.0f : 360.0f;

        float light_amount = saturate(depth_delta * shadow_hardness) * saturate((-depth_delta + object_thickness) * shadow_hardness);

        max_light_amount = max(max_light_amount, light_amount * opacity);

        ray_pos_ndc += cur_step;
        cur_step *= step_growth;
    }

    float shadow_factor = 1 - max_light_amount;
    if (do_nms)
    {
        shadow_factor *= min_slope;
    }
    return shadow_factor;
}

// Ultra-clean, ZERO-NOISE screen-space contact shadow specifically for overhanging hoods, hats, helmets & collars onto faces.
// CRITICAL: Ignores skin-to-skin occluders completely -> mathematically ZERO facial self-shadowing acne, nose banding, or speckling!
float ScreenSpaceHoodShadow(float3 world_position, float scene_depth)
{
    float dist_fade = 1.0f - smoothstep(6.0f, 16.0f, scene_depth);
    if (dist_fade <= 0.01f)
    {
        return 1.0f;
    }

    float3 ray_dir = directional_light_direction.xyz * 0.05f;
    float4 ray_pos_clip = mul(view_projection_matrix, float4(world_position, 1.0f));
    float4 ray_end_clip = mul(view_projection_matrix, float4(world_position + ray_dir, 1.0f));

    float3 ray_pos_ndc = ray_pos_clip.xyz / ray_pos_clip.w;
    ray_pos_ndc.xy = ray_pos_ndc.xy * float2(0.5f, -0.5f) + 0.5f;
    float3 ray_end_ndc = ray_end_clip.xyz / ray_end_clip.w;
    ray_end_ndc.xy = ray_end_ndc.xy * float2(0.5f, -0.5f) + 0.5f;
    float3 ray_step_ndc = ray_end_ndc - ray_pos_ndc;

    float length_uv = max(length(ray_step_ndc.xy), 0.0001f);
    float res_scale = screenDimensions.y / 1080.0f;
    // Fine deterministic micro-steps (~1.6px -> 3.0px, ~28px total reach: catches hood rims, hats & collars cleanly!)
    float3 step_ndc = (ray_step_ndc / length_uv) * screenDimensions.z * (1.75f * res_scale);

    // Deterministic start offset (zero random jitter -> zero salt-pepper grain on skin!)
    ray_pos_ndc += step_ndc * 1.1f;

    float max_occ = 0.0f;
    int2 max_coord = int2(screenDimensions.xy) - 1;

    [unroll]
    for (uint i = 0; i < 12; i++)
    {
        float2 ray_uv = ray_pos_ndc.xy;
        if (any(ray_uv <= 0.001f) || any(ray_uv >= 0.999f))
        {
            break;
        }

        int2 sample_px = clamp(int2(ray_uv * screenDimensions.xy), int2(0, 0), max_coord);
        uint sample_stencil = _g_buffer_stencil.Load(int3(sample_px, 0)).y;

        // ONLY non-skin geometry (hoods, hats, helmets, collars, scarves, walls) can cast shadow onto faces!
        if ((sample_stencil & STENCIL_BIT_CHARACTER_HAIR_SKIN) == 0)
        {
            float2 packed_data = packed_ss_shadow_data.Load(int3(sample_px, 0));
            float sample_depth = packed_data.x;
            float3 sample_normal;
            float opacity;
            UnpackNormalOpacity(packed_data.y, sample_normal, opacity);

            float ray_depth = DeviceToSceneDepth(ray_pos_ndc.z);
            float depth_delta = ray_depth - sample_depth;

            // Smooth physical thickness window for overhanging cloth/armor/walls (1.2cm .. 34cm)
            float hit_front = smoothstep(0.012f, 0.036f, depth_delta);
            float hit_back  = 1.0f - smoothstep(0.18f, 0.34f, depth_delta);
            float step_fade = 1.0f - smoothstep(8.0f, 12.0f, (float)i);
            float occ = hit_front * hit_back * opacity * step_fade;
            max_occ = max(max_occ, occ);
        }

        ray_pos_ndc += step_ndc;
        step_ndc *= 1.06f;
    }

    return 1.0f - max_occ * 0.92f * dist_fade;
}

bool DoScreenSpaceShadows(uint object_mask, uint stencil_bits)
{
    // Skip high-res trees, translucents, hair, and skin/faces (skin uses dedicated noise-free ScreenSpaceHoodShadow!)
    if (object_mask & G_BUFFER_OBJECT_MASK_HIGH_RES_TREE
        || object_mask == G_BUFFER_OBJECT_MASK_TRANSLUCENT
        || object_mask == G_BUFFER_OBJECT_MASK_HAIR
        || (stencil_bits & STENCIL_BIT_CHARACTER_HAIR_SKIN) != 0)
    {
        return false;
    }
    return true;
}

RWTexture2D<float> screen_space_shadow_mask : register(u0);

[numthreads(8, 8, 1)]
void CSMain(uint3 thread_id : SV_DispatchThreadID)
{
    float cascade_shadow_factor = cascade_shadow_mask.Load(int3(thread_id.xy, 0));
    float shadow_factor = 1;
    [branch]
    if (cascade_shadow_factor > 0)
    {
        float device_depth = _g_buffer_depth.Load(int3(thread_id.xy, 0));
        uint object_mask = DecodeGBufferObjectMask(_g_buffer_specular_mask.Load(int3(thread_id.xy, 0)).w);
        uint stencil_bits = _g_buffer_stencil.Load(int3(thread_id.xy, 0)).y;

        bool is_char_skin = ((stencil_bits & STENCIL_BIT_CHARACTER_HAIR_SKIN) != 0)
                         && (object_mask != G_BUFFER_OBJECT_MASK_HAIR);
        bool do_sss = DoScreenSpaceShadows(object_mask, stencil_bits);

        [branch]
        if (device_depth > 0 && is_char_skin)
        {
            float3 world_position = NdcToWorldPosition(ThreadIdDepthToNdc(thread_id.xy, device_depth));
            float scene_depth = DeviceToSceneDepth(device_depth);
            shadow_factor = ScreenSpaceHoodShadow(world_position, scene_depth);
        }
        else if (device_depth > 0 && do_sss)
        {
            float2 packed_data = packed_ss_shadow_data.Load(int3(thread_id.xy, 0));

            float3 normal;
            float opacity;
            UnpackNormalOpacity(packed_data.y, normal, opacity);

            float3 world_position = NdcToWorldPosition(ThreadIdDepthToNdc(thread_id.xy, device_depth));
            float lighting = dot(normal, directional_light_direction.xyz);
            float n_dot_l = max(0, lighting);
        
            bool is_grass = object_mask & G_BUFFER_OBJECT_MASK_GRASS;
            if (is_grass)
            {
                // offset to prevent self shadowing
                world_position += directional_light_direction.xyz * 0.07;
            }

            bool do_nms = do_sss;
            bool is_character = (stencil_bits & STENCIL_BIT_CHARACTER) != 0;
            bool is_tree_sprite = (object_mask & G_BUFFER_OBJECT_MASK_TREE_SPRITE) != 0;
            // Require forward-facing light on characters too (prevents back-side acne & flickering noise on armor)
            if (lighting >= (is_character ? 0.08f : 0.0f) || is_grass || opacity == 0 || is_tree_sprite)
            {
                float3 view_direction = normalize(cameraPosition.xyz - world_position);

                if (is_tree_sprite)
                {
                    world_position += view_direction * (max(0, dot(-view_direction.xy, directional_light_direction.xy) * 2 - 1)) * 3;
                }

                if (is_character)
                {
                    do_nms = false;
                }
                // Keep world thickness tight (0.45m instead of 4.0m) so thin wooden beams & foreground characters
                // NEVER cast giant dark screen-space shadow halos onto rock walls or grass meters behind them!
                float max_object_thickness = is_character ? 0.08f : 0.45f;
                float bias_scale = is_character ? 0.55f : 0.2f + (1.0f - n_dot_l) * 0.8f;
                float sss_noise = is_character ? GetAnimatedBlueNoiseRepeat(int2(thread_id.xy), 16).r : GetStaticBlueNoise(thread_id.xy).r;
                shadow_factor = ScreenSpaceShadows(world_position, sss_noise, is_tree_sprite, max_object_thickness, bias_scale, lighting, do_nms);
            }
        }
    }
    screen_space_shadow_mask[thread_id.xy] = shadow_factor;
}
