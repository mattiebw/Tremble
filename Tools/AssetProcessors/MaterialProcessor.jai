// mware(@todo): This is very hacky, as it has lots of copy-pasted code from Render/Material.jai.
// We need to merge this code, but preferably without pulling that out into a module, as that all
// depends on Asset system types.
// What we probably have to do is rework the asset preprocessor to be part of the main game code,
// and then run that in a #run block.

Material_Source :: struct
{
    shader: string;
    albedo: string;
    normal: string;
}

Material_Asset :: struct
{
    id: s64;
    shader: u64;
    albedo: u64;
    normal: u64;
}

material_processor_cook :: (state: *void, info: *Asset_Cook_Info) -> success: bool
{
    success, material := json_parse_file(info.inPath, Material_Source);
    if !success
    {
        array_add(*info.errors, tprint("Failed to parse material file '%'", info.inPath));
        return false;
    }

    asset: Material_Asset;
    asset.shader = ifx material.shader.count > 0 then native_XXH64(material.shader.data, xx material.shader.count, ASSET_HASH_SEED) else 0;
    asset.albedo = ifx material.albedo.count > 0 then native_XXH64(material.albedo.data, xx material.albedo.count, ASSET_HASH_SEED) else 0;
    asset.normal = ifx material.normal.count > 0 then native_XXH64(material.normal.data, xx material.normal.count, ASSET_HASH_SEED) else 0;
    builder: String_Builder;
    append_raw(*builder, MATERIAL_MAGIC);
    append(*builder, xx *asset, xx size_of(Material_Asset));

    path := path_strip_filename(info.outPath);
    make_directory_if_it_does_not_exist(path, true);
    outWithExtension := path_ensure_extension(info.outPath, MATERIAL_EXTENSION);
    success = write_entire_file(outWithExtension, builder_to_string(*builder));
    if !success
    {
        array_add(*info.errors, tprint("Failed to write material asset file '%'", outWithExtension));
        return false;
    }

    return true;
}

MATERIAL_EXTENSION :: "tmat";
ASSET_HASH_SEED    :: 0x4D454F57; // hex for "MEOW"!
MATERIAL_MAGIC     :  u32 : 0x4D415454; // "MATT"

#scope_file

#import "Basic";
#import "jaison";
#import "xxHash";
