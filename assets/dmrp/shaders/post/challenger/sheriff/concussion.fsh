#version 330
#extension GL_ARB_separate_shader_objects : require

uniform sampler2D InSampler;
uniform sampler2D HistorySampler;

layout(std140) uniform SamplerInfo {
    vec2 OutSize;
    vec2 InSize;
    vec2 HistorySize;
};

layout(std140) uniform MotionChromaConfig {
    float MotionStrength;
    float AberrationPixels;
    float CenterFadeStart;
    float CenterFadeEnd;
};

layout(location = 0) in vec2 texCoord;
layout(location = 0) out vec4 fragColor;

void main() {

    // ==================================
    // 1. CHROMATIC ABERRATION
    // ==================================

    vec2 fromCenter = texCoord - vec2(0.5);
    float radius = length(fromCenter);

    float edgeFactor = smoothstep(
        CenterFadeStart,
        CenterFadeEnd,
        radius
    );

    vec2 direction = fromCenter / max(radius, 0.00001);

    vec2 chromaticOffset =
        direction * (AberrationPixels / InSize) * edgeFactor;

    vec2 redUV = clamp(
        texCoord + chromaticOffset,
        vec2(0.0),
        vec2(1.0)
    );

    vec2 blueUV = clamp(
        texCoord - chromaticOffset,
        vec2(0.0),
        vec2(1.0)
    );

    float red = texture(InSampler, redUV).r;
    float green = texture(InSampler, texCoord).g;
    float blue = texture(InSampler, blueUV).b;

    vec3 currentColor = vec3(red, green, blue);


    // ==================================
    // 2. TEMPORAL MOTION BLUR
    // ==================================

    vec4 previousFrame = texture(
        HistorySampler,
        texCoord
    );

    float historyValid = step(0.5, previousFrame.a);

    float blendAmount = MotionStrength * historyValid;

    vec3 finalColor = mix(
        currentColor,
        previousFrame.rgb,
        blendAmount
    );


    // ==================================
    // 3. OUTPUT
    // ==================================

    fragColor = vec4(finalColor, 1.0);
}
