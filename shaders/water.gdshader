
shader_type spatial;
render_mode cull_disabled, depth_draw_never;

// ========================
// COLORS
// ========================

group_uniforms Colors;

uniform vec4 shallow_color : source_color = vec4(0.475, 0.788, 0.765, 1.0);
uniform vec4 deep_color : source_color = vec4(0.157, 0.427, 0.569, 1.0);
uniform vec4 foam_color : source_color = vec4(0.88, 0.96, 0.93, 1.0);
uniform vec4 ripple_color : source_color = vec4(0.65, 0.88, 0.85, 1.0);

uniform float depth_distance = 3.0;
uniform float shallow_opacity : hint_range(0.0, 1.0) = 0.65;
uniform float deep_opacity : hint_range(0.0, 1.0) = 0.95;

// ========================
// FLOW
// ========================

group_uniforms Flow;

uniform bool reverse_flow = false;

uniform sampler2D noise_texture : repeat_enable, filter_linear_mipmap;

uniform float flow_speed = 0.15;
uniform float noise_scale = 0.5;

// ========================
// RIPPLES
// ========================

group_uniforms Ripples;

uniform float ripple_scale = 1.5;
uniform float ripple_strength : hint_range(0.0, 1.0) = 0.25;
uniform float ripple_threshold : hint_range(0.0, 1.0) = 0.45;
uniform float ripple_softness = 0.08;

// ========================
// SHORELINE FOAM
// ========================

group_uniforms Foam;

uniform bool enable_foam = true;
uniform float foam_width = 0.35;
uniform float foam_noise_scale = 1.5;
uniform float foam_noise_strength = 0.15;
uniform float foam_speed = 0.1;
uniform float foam_softness = 0.08;

// ========================
// SURFACE WAVES
// ========================

group_uniforms Waves;

uniform float wave_height = 0.025;
uniform float wave_frequency = 2.0;
uniform float wave_speed = 1.2;

// ========================
// LIGHTING
// ========================

group_uniforms Lighting;

uniform float water_roughness : hint_range(0.0, 1.0) = 0.35;
uniform float water_specular : hint_range(0.0, 1.0) = 0.3;
uniform float fresnel_strength : hint_range(0.0, 1.0) = 0.15;

// ========================
// DEPTH
// ========================

group_uniforms Depth;

uniform sampler2D depth_texture :
    hint_depth_texture, repeat_disable, filter_nearest;

// ========================
// VERTEX
// ========================

void vertex() {
    // UV.x = distance along the river.
    // UV.y = distance across the river.

    float direction = reverse_flow ? -1.0 : 1.0;

    float wave = sin(
        UV.x * wave_frequency
        - TIME * wave_speed * direction
    );

    wave += sin(
        UV.y * wave_frequency * 0.7
        + TIME * wave_speed * 0.6
    ) * 0.5;

    VERTEX.y += wave * wave_height;
}

// ========================
// FRAGMENT
// ========================

void fragment() {

    float direction = reverse_flow ? -1.0 : 1.0;

    // ========================
    // WATER DEPTH
    // ========================

    float scene_depth = texture(
        depth_texture, SCREEN_UV
    ).r;

    #if CURRENT_RENDERER == RENDERER_COMPATIBILITY
        vec3 ndc = vec3(SCREEN_UV, scene_depth) * 2.0 - 1.0;
    #else
        vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, scene_depth);
    #endif

    vec4 view_position = INV_PROJECTION_MATRIX
        * vec4(ndc, 1.0);

    view_position.xyz /= view_position.w;

    float background_depth = -view_position.z;
    float surface_depth = -VERTEX.z;

    float water_depth = max(
        background_depth - surface_depth,
        0.0
    );

    float depth_factor = smoothstep(
        0.0,
        depth_distance,
        water_depth
    );

    vec3 water_color = mix(
        shallow_color.rgb,
        deep_color.rgb,
        depth_factor
    );

    // ========================
    // FLOWING NOISE
    // ========================

    vec2 flow_uv = UV * noise_scale
        - vec2(TIME * flow_speed * direction, 0.0);

    float flow_noise = texture(
        noise_texture,
        flow_uv
    ).r;

    water_color *= mix(0.9, 1.1, flow_noise);

    // ========================
    // SURFACE RIPPLES
    // ========================

    vec2 ripple_uv = UV * ripple_scale
        - vec2(TIME * flow_speed * direction, 0.0);

    float ripple_a = texture(
        noise_texture,
        ripple_uv
    ).r;

    float ripple_b = texture(
        noise_texture,
        ripple_uv * 0.7
        + vec2(TIME * 0.04 * direction, 0.0)
    ).r;

    float ripple_noise = ripple_a * ripple_b;

    float ripples = smoothstep(
        ripple_threshold - ripple_softness,
        ripple_threshold + ripple_softness,
        ripple_noise
    );

    water_color = mix(
        water_color,
        ripple_color.rgb,
        ripples * ripple_strength
    );

    // ========================
    // SHORELINE FOAM
    // ========================

    float foam = 0.0;

    if (enable_foam) {

        vec2 foam_uv = UV * foam_noise_scale
            - vec2(TIME * foam_speed * direction, 0.0);

        float foam_noise = texture(
            noise_texture,
            foam_uv
        ).r;

        float animated_width = max(
            foam_width
            + (foam_noise - 0.5) * foam_noise_strength,
            0.001
        );

        foam = 1.0 - smoothstep(
            animated_width,
            animated_width + foam_softness,
            water_depth
        );

        water_color = mix(
            water_color,
            foam_color.rgb,
            foam
        );
    }

    // ========================
    // FRESNEL
    // ========================

    float fresnel = pow(
        1.0 - clamp(
            dot(normalize(NORMAL), normalize(VIEW)),
            0.0,
            1.0
        ),
        3.0
    );

    water_color = mix(
        water_color,
        ripple_color.rgb,
        fresnel * fresnel_strength
    );

    // ========================
    // FINAL OUTPUT
    // ========================

    ALBEDO = water_color;

    float opacity = mix(
        shallow_opacity,
        deep_opacity,
        depth_factor
    );

    ALPHA = mix(opacity, 1.0, foam);

    ROUGHNESS = water_roughness;
    SPECULAR = water_specular;
    METALLIC = 0.0;
}
