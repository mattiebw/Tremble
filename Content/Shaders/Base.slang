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

struct Constants
{
    row_major float4x4 model;
    row_major float4x4 mvp;
    float time;
}

[[vk::binding(0)]] ConstantBuffer<Constants> gConstants;
[[vk::binding(1)]] Sampler2D gAlbedo;
[[vk::binding(2)]] Sampler2D gNormal;

VertexOutput defaultVertexMain(VertexInput input)
{
    precise float4 worldPos = mul(gConstants.mvp, float4(input.position, 1.0));

    VertexOutput output;
    output.position = worldPos;
    output.normal = mul(gConstants.model, float4(input.normal, 0.0)).xyz;
    output.uv = input.uv;
    return output;
}
