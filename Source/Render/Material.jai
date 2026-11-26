// mware(@todo): The material serialization functions are super fragile; they are simply dumping the memory of the struct to disk. 
// This will break if the struct is changed in any way, or if the program is run on a different architecture. 
// Furthermore, we assume that the Asset_Refs are IDs and not pointers, we do no checks in serialize to ensure that, and we do not resolve the IDs.

material_serialise :: (using material: *MaterialAsset, builder: *String_Builder)
{
    append_raw(builder, MATERIAL_MAGIC);
    append(builder, xx material, xx size_of(MaterialAsset));
}

material_deserialise :: (using material: *MaterialAsset, data: *u8, size: s64) -> success: bool
{
    MATERIAL_SIZE :: size_of(type_of(MATERIAL_MAGIC)) + size_of(MaterialAsset);

    if size < MATERIAL_SIZE
    {
        log_core_error("Material data is too small to be valid. Was given % bytes, but expected at least % bytes.", size, MATERIAL_SIZE);
        return false;
    }

    magic := cast(*u32)data;
    if magic.* != MATERIAL_MAGIC
    {
        log_core_error("Material data has invalid magic number.");
        return false;
    }

    data += size_of(type_of(MATERIAL_MAGIC));

    prevId := material.id;
    material.* = (cast(*MaterialAsset)data).*;
    material.id = prevId; // Preserve the ID, since it is not serialized.

    return true;
}

bind_material :: (using renderer: *Renderer, material: *MaterialAsset)
{
    mat := ifx material then material else renderer.defaultMaterial.asset;

    if (renderer.currentMaterial == mat)
        return;

    glUseProgram(mat.shader.asset.shader.programId);

    if mat.albedo.asset
        glBindTextureUnit(1, mat.albedo.asset.texture.id);

    renderer.currentMaterial = mat;
}

MATERIAL_MAGIC     :  u32 : 0x4D415454; // "MATT"
MATERIAL_EXTENSION :: "tmat";

#scope_file;

using gl;

#import "GL";
