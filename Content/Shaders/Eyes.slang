#include "Base.slang"

[shader("vertex")]
VertexOutput vertexMain(VertexInput input)
{
    return defaultVertexMain(input);
}

[shader("pixel")]
float4 pixelMain(VertexOutput input) : SV_TARGET
{
    // EVIL RED MONKEY EYES
    return float4(1, 0, 0, 1);
}
