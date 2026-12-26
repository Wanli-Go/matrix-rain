#include <metal_stdlib>
using namespace metal;

// One glyph, or one head glow, per instance. Colors are premultiplied and sRGB-encoded, like a canvas;
// the composite pass converts to the extended linear space of the screen, where values above 1 are HDR.
struct Instance { float2 pos; float2 size; float4 uv; float4 color; };
struct GlyphOut { float4 position [[position]]; float2 uv; float2 local; float4 color; float4 extra; };

vertex GlyphOut glyphVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                            const device Instance *inst [[buffer(0)]], constant float2 &viewport [[buffer(1)]]) {
    Instance i = inst[iid];
    float2 corner = float2(vid & 1, vid >> 1), p = i.pos + corner * i.size;
    GlyphOut o;
    o.position = float4(p.x / viewport.x * 2 - 1, 1 - p.y / viewport.y * 2, 0, 1);
    o.uv = i.uv.xy + corner * i.uv.zw; o.local = corner; o.color = i.color; o.extra = i.uv;
    return o;
}

fragment float4 glyphFragment(GlyphOut in [[stage_in]], texture2d<float> atlas [[texture(0)]]) {
    if (in.extra.w < 0) {   // head glow: a radial gradient from the lit color to the theme color, added (alpha 0)
        float d = length(in.local * 2 - 1);
        float a = d < 0.3 ? mix(0.55, 0.2, d / 0.3) : mix(0.2, 0.0, saturate((d - 0.3) / 0.7));
        return float4(mix(in.color.rgb, in.extra.rgb, saturate(d / 0.3)) * a * in.color.a, 0);
    }
    constexpr sampler s(filter::linear, address::clamp_to_edge);
    return in.color * atlas.sample(s, in.uv).r;
}

struct FullOut { float4 position [[position]]; float2 uv; };
vertex FullOut fullscreenVertex(uint vid [[vertex_id]]) {
    float2 p = float2((vid << 1) & 2, vid & 2);
    FullOut o; o.position = float4(p * 2 - 1, 0, 1); o.uv = float2(p.x, 1 - p.y);
    return o;
}

struct Post { float bloom; float dim; };
fragment float4 compositeFragment(FullOut in [[stage_in]], texture2d<float> scene [[texture(0)]],
                                  texture2d<float> bloom [[texture(1)]], constant Post &p [[buffer(0)]]) {
    constexpr sampler s(filter::linear, address::clamp_to_edge);
    float3 c = scene.sample(s, in.uv).rgb;
    c += bloom.sample(s, in.uv).rgb * p.bloom * (1 - saturate(c));             // screen blend, still valid above white
    float r = length((in.uv - float2(0.5, 0.42)) / float2(1.3, 0.85));
    c *= (1 - 0.7 * saturate((r - 0.5) / 0.5)) * p.dim;                          // vignette
    return float4(select(pow((c + 0.055) / 1.055, 2.4), c / 12.92, c <= 0.04045), 1);
}
