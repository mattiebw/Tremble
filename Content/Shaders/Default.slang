struct VertexInput
{
    float3 position : POSITION;
    float3 normal   : NORMAL;
    float2 uv       : TEXCOORD0;
    uint texId      : TEXID;
};

struct VertexOutput
{
    float4 position : SV_POSITION;
    float3 normal   : NORMAL;
    float2 uv       : TEXCOORD0;
    uint texId      : TEXID;
};

struct Transform
{
    row_major float4x4 mvp;
    row_major float4x4 model;
}

__glsl_extension(GL_ARB_bindless_texture)
float4 sampleBindless(uint2 handle, float2 uv)
{
    __target_switch
    {
    case glsl:
        __intrinsic_asm "texture(sampler2D($0), $1)";
    }
}

[[vk::binding(0)]] ConstantBuffer<Transform> gTransform;
[[vk::binding(1)]] StructuredBuffer<uint2> gTexHandles;

[shader("vertex")]
VertexOutput vertexMain(VertexInput input)
{
    VertexOutput output;

    // float4 worldPos = mul(gTransform.model, float4(input.position, 1.0));
    precise float4 worldPos = mul(gTransform.mvp, float4(input.position, 1.0));
    output.position = worldPos;

    output.normal = mul(gTransform.model, float4(input.normal, 0.0)).xyz;
    output.uv = input.uv;
    output.texId = input.texId;
    return output;
}

[shader("pixel")]
float4 pixelMain(VertexOutput input) : SV_TARGET
{
    float4 albedo = sampleBindless(gTexHandles[input.texId], input.uv);

    float3 lightDir = normalize(float3(0.4, 0.8, 0.3));
    float3 normal = normalize(input.normal);

    // Half-Lambert: remap [-1,1] -> [0,1] and square for a soft falloff
    float wrap = dot(normal, lightDir) * 0.5 + 0.5;
    wrap *= wrap;

    // Hemispheric ambient: slightly brighter from above, never fully dark
    float hemi = normal.y * 0.5 + 0.5;

    float ambient = lerp(0.65, 0.85, hemi); // base fullbright level
    float light = ambient + wrap * 0.25;    // gentle directional modelling

    return float4(albedo.rgb * saturate(light), albedo.a);
}
