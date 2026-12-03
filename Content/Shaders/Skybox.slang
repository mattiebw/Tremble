#include "Base.slang"

[shader("vertex")]
VertexOutput vertexMain(VertexInput input)
{
    return defaultVertexMain(input);
}

[shader("pixel")]
float4 pixelMain(VertexOutput input) : SV_TARGET
{
    return gAlbedo.Sample(input.uv);
}
