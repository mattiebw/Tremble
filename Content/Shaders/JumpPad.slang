#include "Base.slang"

[shader("vertex")]
VertexOutput vertexMain(VertexInput input)
{
    return defaultVertexMain(input);
}

[shader("pixel")]
float4 pixelMain(VertexOutput input) : SV_TARGET
{
    float2 uv = input.uv;
    uv.y += gConstants.time;

    float4 albedo = gAlbedo.Sample(uv);
    albedo.a *= saturate(2.5 - input.uv.y);
    albedo.a *= saturate(input.uv.y - 0.01);
    if (albedo.a < 0.1) discard;

    return albedo;
}
