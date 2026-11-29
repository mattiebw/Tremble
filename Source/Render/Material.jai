// mware(@todo): The material serialization functions are super fragile; they are simply dumping the memory of the struct to disk. 
// This will break if the struct is changed in any way, or if the program is run on a different architecture. 
// Furthermore, we assume that the Asset_Refs are IDs and not pointers, we do no checks in serialize to ensure that, and we do not resolve the IDs.

MaterialAsset :: struct @Asset
{
    using #as asset: Asset;
    shader: Asset_Ref(ShaderAsset);
    albedos: [..]Asset_Ref(TextureAsset);

    // GL stuff
    albedoList: [..]GLuint64;
    albedoListBuffer: GLuint;
}

unload_material_asset :: (asset: *MaterialAsset)
{
    if asset.albedoListBuffer != 0
    {
        glDeleteBuffers(1, *asset.albedoListBuffer);
        asset.albedoListBuffer = 0;
    }

    array_free(asset.albedoList);
    array_free(asset.albedos);
}

process_material :: (loadInfo: *Asset_Load_Info) -> processed: bool, success: bool
{
    if path_extension(loadInfo.inPath) != "tmat"
        return false, false;

    fileData := read_entire_file(loadInfo.inPath);
    if !fileData
    {
        log_core_error("Failed to read material file: %", loadInfo.inPath);
        return true, false;
    }
    defer free(fileData);

    material: MaterialAsset;
    success := material_deserialise(*material, fileData.data, fileData.count);
    if !success
        return true, false;

    add_asset_with_path(loadInfo.relPath, *material);

    return true, true;
} @AssetLoader

postprocess_material :: (using material: *MaterialAsset, renderer: *Renderer)
{
    array_resize(*material.albedoList, material.albedos.count);

    for texRef: material.albedos
    {
        if !texRef.asset
        {
            log_core_error("Material asset has invalid texture reference at index %", it_index);
            continue;
        }

        material.albedoList[it_index] = texRef.asset.texture.handle;
    }

    glGenBuffers(1, *material.albedoListBuffer);
    glBindBuffer(GL_SHADER_STORAGE_BUFFER, material.albedoListBuffer);
    glNamedBufferData(material.albedoListBuffer, xx size_of(GLuint64) * material.albedoList.count, material.albedoList.data, GL_STATIC_DRAW);
}

material_serialise :: (using material: *MaterialAsset, builder: *String_Builder)
{
    append_raw(builder, MATERIAL_MAGIC);
    append(builder, xx *material.shader, xx size_of(Asset_Ref(ShaderAsset)));
    append(builder, xx *material.albedos.count, xx size_of(s64));
    append(builder, xx material.albedos.data, xx size_of(Asset_Ref(TextureAsset)) * material.albedos.count);
}

material_deserialise :: (using material: *MaterialAsset, inData: *u8, size: s64) -> success: bool
{
    data := string.{
        data = inData,
        count = size
    };

    MATERIAL_SIZE :: size_of(type_of(MATERIAL_MAGIC)) + size_of(Asset_Ref(ShaderAsset)) + size_of(s64);

    if size < MATERIAL_SIZE
    {
        log_core_error("Material data is too small to be valid. Was given % bytes, but expected at least % bytes.", size, MATERIAL_SIZE);
        return false;
    }

    magic := ReadFromStr(*data, u32).*;
    if magic != MATERIAL_MAGIC
    {
        log_core_error("Material data has invalid magic number.");
        return false;
    }

    material.shader = ReadFromStr(*data, Asset_Ref(ShaderAsset)).*;
    texCount := ReadFromStr(*data, s64).*;
    texDataSize := xx size_of(Asset_Ref(TextureAsset)) * texCount;
    if data.count < texDataSize
    {
        log_core_error("Material data is too small to contain % texture references. Was given % bytes, but expected at least % bytes.", texCount, data.count, texDataSize);
        return false;
    }
    // mware(@todo): Safety check texCount to ensure it is not too large, to avoid OOM or other issues.
    array_resize(*material.albedos, texCount);
    memcpy(material.albedos.data, data.data, texDataSize);

    return true;
}

bind_material :: (using renderer: *Renderer, material: *MaterialAsset)
{
    mat := ifx material then material else renderer.defaultMaterial.asset;

    if (renderer.currentMaterial == mat)
        return;

    glUseProgram(mat.shader.asset.shader.programId);
    glBindBufferBase(GL_SHADER_STORAGE_BUFFER, 1, mat.albedoListBuffer); // mware(@todo): Hardcoded! :(

    renderer.currentMaterial = mat;
}

MATERIAL_MAGIC     :  u32 : 0x4D415454; // "MATT"
MATERIAL_EXTENSION :: "tmat";

#scope_file;

using gl;

#import "Basic";
#import "Utility";
#import "GL"(ENABLE_ALL_EXTENSIONS = true);
