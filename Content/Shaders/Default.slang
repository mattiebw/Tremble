#include "Base.slang"

[shader("vertex")]
VertexOutput vertexMain(VertexInput input)
{
    return defaultVertexMain(input);
}

[shader("pixel")]
float4 pixelMain(VertexOutput input) : SV_TARGET
{
    float4 albedo = gAlbedo.Sample(input.uv);

    float3 lightDir = normalize(float3(0.4, 0.8, 0.3));
    float3 normal = normalize(input.normal);

    float wrap = dot(normal, lightDir) * 0.5 + 0.5;
    wrap *= wrap;

    float hemi = normal.y * 0.5 + 0.5;

    float ambient = lerp(0.65, 0.85, hemi);
    float light = ambient + wrap * 0.25; 

    return float4(albedo.rgb * saturate(light), albedo.a);
}
