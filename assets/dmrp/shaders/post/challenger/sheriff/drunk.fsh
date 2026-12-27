#version 330
#extension GL_ARB_separate_shader_objects : require

#include <minecraft:globals.glsl>

uniform sampler2D InSampler;

layout(std140) uniform SamplerInfo {
    vec2 OutSize;
    vec2 InSize;
};

layout(std140) uniform DrunkConfig {
    float WobblePixels;
    float DoubleVisionPixels;
    float ChromaticPixels;
    float RadialBlurPixels;
    float VignetteStrength;
    float Desaturation;
    float ContrastReduction;
    float Zoom;
};

layout(location = 0) in vec2 texCoord;
layout(location = 0) out vec4 fragColor;

vec2 safeUV(vec2 uv) {
    return clamp(uv, vec2(0.001), vec2(0.999));
}

vec3 sampleScene(vec2 uv) {
    return texture(InSampler, safeUV(uv)).rgb;
}

void main() {
    // GameTime is supplied by minecraft:globals.glsl.
    // It follows Minecraft's global game-time clock, not the moment this effect is added.
    float t = GameTime * 1200.0;

    // Slowly vary the intensity so the effect has stronger and weaker moments.
    float peak = 0.5 + 0.5 * sin(t * 0.29 + 0.7);
    float intensity = mix(0.78, 1.0, peak);

    // Screen-space radial mask: 0 at the centre, about 1 at the corners.
    vec2 fromCenterPixels = (texCoord - vec2(0.5)) * InSize;
    float distancePixels = length(fromCenterPixels);
    float cornerDistance = length(InSize * 0.5);
    float radius01 = clamp(distancePixels / max(cornerDistance, 1.0), 0.0, 1.0);
    float edgeStrength = radius01 * radius01;

    vec2 radialDirection = distancePixels > 0.001
        ? fromCenterPixels / distancePixels
        : vec2(0.0);

    // 1) Slight zoom into the centre to keep displaced edge samples on-screen.
    vec2 uv = vec2(0.5) + (texCoord - vec2(0.5)) / max(Zoom, 1.001);

    // 2) Slow horizontal and vertical wave wobble, measured in screen pixels.
    float waveX = sin(texCoord.y * 9.0 + t * 0.91)
                + 0.40 * sin(texCoord.y * 19.0 - t * 0.73);
    float waveY = cos(texCoord.x * 7.0 - t * 0.85)
                + 0.35 * cos(texCoord.x * 15.0 + t * 0.69);

    vec2 wobble = vec2(waveX, waveY) * (WobblePixels * intensity) / InSize;
    uv = safeUV(uv + wobble);

    // 3) Radial blur: two extra samples along the outward radial direction.
    float blurPixels = RadialBlurPixels * edgeStrength * intensity;
    vec2 blurOffset = radialDirection * (blurPixels / InSize);

    vec3 centreSample = sampleScene(uv);
    vec3 radialPlus = sampleScene(uv + blurOffset);
    vec3 radialMinus = sampleScene(uv - blurOffset);
    vec3 radialColor = centreSample * 0.50
                     + radialPlus * 0.25
                     + radialMinus * 0.25;

    // 4) Chromatic aberration grows quadratically towards the screen edges.
    vec2 chromaOffset = radialDirection
        * (ChromaticPixels * edgeStrength * intensity / InSize);

    float red = sampleScene(uv + chromaOffset).r;
    float green = radialColor.g;
    float blue = sampleScene(uv - chromaOffset).b;
    vec3 baseColor = vec3(red, green, blue);

    // 5) Double vision: opposite ghost samples move on a Lissajous-like path.
    vec2 lissajous = vec2(
        sin(t * 0.61),
        cos(t * 0.87 + 1.1)
    );
    vec2 ghostOffset = lissajous
        * (DoubleVisionPixels * intensity / InSize);

    vec3 ghostA = sampleScene(uv + ghostOffset);
    vec3 ghostB = sampleScene(uv - ghostOffset);

    vec3 color = baseColor * 0.62
               + ghostA * 0.19
               + ghostB * 0.19;

    // 6) At stronger moments, slightly desaturate and flatten contrast.
    float luminance = dot(color, vec3(0.2126, 0.7152, 0.0722));
    color = mix(color, vec3(luminance), Desaturation * peak);

    float contrast = 1.0 - ContrastReduction * peak;
    color = (color - vec3(0.5)) * contrast + vec3(0.5);

    // 7) Tunnel vision / vignette, darkest at the outer corners.
    float vignette = smoothstep(0.48, 1.0, radius01);
    color *= 1.0 - VignetteStrength * vignette;

    fragColor = vec4(clamp(color, 0.0, 1.0), 1.0);
}
