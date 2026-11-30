// mware(@todo): The material serialization functions are super fragile; they are simply dumping the memory of the struct to disk. 
// This will break if the struct is changed in any way, or if the program is run on a different architecture. 
// Furthermore, we assume that the Asset_Refs are IDs and not pointers, we do no checks in serialize to ensure that, and we do not resolve the IDs.

MaterialAsset :: struct @Asset
{
    using #as asset: Asset;

    shader: Asset_Ref(ShaderAsset);
    albedo: Asset_Ref(TextureAsset);
    normal: Asset_Ref(TextureAsset);
}

unload_material_asset :: (asset: *MaterialAsset)
{
    // No-op for now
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

material_serialise :: (using material: *MaterialAsset, builder: *String_Builder)
{
    append_raw(builder, MATERIAL_MAGIC);
    append(builder, xx *material.shader, xx size_of(Asset_Ref(ShaderAsset)));
    append(builder, xx *material.albedo, xx size_of(Asset_Ref(TextureAsset)));
    append(builder, xx *material.normal, xx size_of(Asset_Ref(TextureAsset)));
}

material_deserialise :: (using material: *MaterialAsset, inData: *u8, size: s64) -> success: bool
{
    data := string.{
        data = inData,
        count = size
    };

    MATERIAL_SIZE :: size_of(type_of(MATERIAL_MAGIC)) + size_of(Asset_Ref(ShaderAsset)) + (size_of(Asset_Ref(TextureAsset)) * 2);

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
    material.albedo = ReadFromStr(*data, Asset_Ref(TextureAsset)).*;
    material.normal = ReadFromStr(*data, Asset_Ref(TextureAsset)).*;

    return true;
}

bind_material :: (using renderer: *Renderer, material: *MaterialAsset)
{
    mat: *MaterialAsset;
    if material
    {
        mat = material;
        if !mat.shader.asset || !mat.shader.asset.shader.programId
        {
            log_render_error("Material shader is not loaded.");
            mat = renderer.defaultMaterial.asset;
        }
    }
    else mat = renderer.defaultMaterial.asset;

    if (renderer.currentMaterial == mat)
        return;

    glUseProgram(mat.shader.asset.shader.programId);
    glBindTextureUnit(1, mat.albedo.asset.texture.id);
    glBindTextureUnit(2, mat.normal.asset.texture.id);

    renderer.currentMaterial = mat;
}

MATERIAL_MAGIC     :  u32 : 0x4D415454; // "MATT"
MATERIAL_EXTENSION :: "tmat";

#scope_file;

using gl;

#import "Basic";
#import "Utility";
#import "GL"(ENABLE_ALL_EXTENSIONS = true);
