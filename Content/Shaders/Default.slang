struct VertexInput
{
    float3 position : POSITION;
    float3 normal   : NORMAL;
    float2 uv : TEXCOORD0;
};

struct VertexOutput
{
    float4 position : SV_POSITION;
    float3 normal   : NORMAL;
    float2 uv : TEXCOORD0;
};

struct Transform
{
    row_major float4x4 mvp;
    row_major float4x4 model;
}

[[vk::binding(0)]] ConstantBuffer<Transform> gTransform;
[[vk::binding(1)]] Sampler2D gAlbedo;

[shader("vertex")]
VertexOutput vertexMain(VertexInput input)
{
    VertexOutput output;

    // float4 worldPos = mul(gTransform.model, float4(input.position, 1.0));
    output.position = mul(gTransform.mvp, float4(input.position, 1.0));

    output.normal = mul(gTransform.model, float4(input.normal, 0.0)).xyz;
    output.uv = input.uv;
    return output;
}

[shader("pixel")]
float4 pixelMain(VertexOutput input) : SV_TARGET
{
    float4 albedo = gAlbedo.Sample(input.uv);

    float3 lightDir = normalize(float3(0.4, 0.8, 0.3));
    float3 normal = normalize(input.normal);
    float diffuse = max(dot(normal, lightDir), 0.0);

    return float4(albedo.rgb * diffuse, albedo.a);
}
