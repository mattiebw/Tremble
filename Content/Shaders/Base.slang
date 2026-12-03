struct VertexInput
{
    float3 position : POSITION;
    float3 normal   : NORMAL;
    float2 uv       : TEXCOORD0;
};

struct VertexOutput
{
    float4 position : SV_POSITION;
    float3 normal   : NORMAL;
    float2 uv       : TEXCOORD0;
};

struct Transform
{
    row_major float4x4 model;
    row_major float4x4 mvp;
}

[[vk::binding(0)]] ConstantBuffer<Transform> gTransform;
[[vk::binding(1)]] Sampler2D gAlbedo;
[[vk::binding(2)]] Sampler2D gNormal;

VertexOutput defaultVertexMain(VertexInput input)
{
    precise float4 worldPos = mul(gTransform.mvp, float4(input.position, 1.0));

    VertexOutput output;
    output.position = worldPos;
    output.normal = mul(gTransform.model, float4(input.normal, 0.0)).xyz;
    output.uv = input.uv;
    return output;
}
