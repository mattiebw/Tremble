struct VertexInput
{
    float3 position : POSITION;
    float3 normal   : NORMAL;
    float2 uv       : TEXCOORD0;
}

struct VertexOutput
{
    float4 position : SV_POSITION;
    float3 normal   : NORMAL;
    float2 uv       : TEXCOORD0;
}

[shader("vertex")]
VertexOutput vertexMain(VertexInput input)
{
    VertexOutput output;
    output.position = float4(input.position, 1.0);
    output.normal = input.normal;
    output.uv = input.uv;
    return output;
}

Texture2D    gAlbedoTexture;
SamplerState gAlbedoSampler;

[shader("pixel")]
float4 pixelMain(VertexOutput input) : SV_TARGET
{
    float4 albedo = gAlbedoTexture.Sample(gAlbedoSampler, input.uv);

    float3 lightDir = normalize(float3(0.4, 0.8, 0.3));
    float3 normal = normalize(input.normal);
    float diffuse = max(dot(normal, lightDir), 0.0);

    return float4(albedo.rgb * diffuse, albedo.a);
}
