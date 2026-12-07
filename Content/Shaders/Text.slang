struct TextVertexInput
{
    float3 position : POSITION;
    float4 color    : COLOR;
    float2 uv       : TEXCOORD0;
};

struct TextVertexOutput
{
    float4 position : SV_POSITION;
    float4 color    : COLOR;
    float2 uv       : TEXCOORD0;
};

struct Constants
{
    row_major float4x4 model;
    row_major float4x4 mvp;
    float time;
}

[[vk::binding(0)]] ConstantBuffer<Constants> gConstants;
[[vk::binding(1)]] Sampler2D gAtlas;

[shader("vertex")]
TextVertexOutput vertexMain(TextVertexInput input)
{
    precise float4 worldPos = mul(gConstants.mvp, float4(input.position, 1.0));

    TextVertexOutput output;
    output.position = worldPos;
    output.color = input.color;
    output.uv = input.uv;
    return output;
}

[shader("pixel")]
float4 pixelMain(TextVertexOutput input) : SV_TARGET
{
    const float pixelRange = 2.0f;

    float4 color = gAtlas.Sample(input.uv);
    float3 msd   = color.rgb;
    float  sd    = median3(msd.r, msd.g, msd.b);

    uint width, height;
    gAtlas.GetDimensions(width, height);

    float2 unitRange     = float2(pixelRange) / float2(width, height);
    float2 screenTexSize = float2(1.0) / fwidth(input.uv);
    float  screenPxRange = max(0.5 * dot(unitRange, screenTexSize), 1.0);
    float  screenPxDist  = screenPxRange * (sd - 0.5);
    float  opacity       = clamp(screenPxDist + 0.5, 0.0, 1.0);

    if (opacity == 0) discard;

    return float4(input.color.rgb, input.color.a * opacity);
}
