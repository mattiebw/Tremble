Material_Source :: struct
{
    shader: string;
    albedos: [..]string;
}

material_processor_cook :: (state: *void, info: *Asset_Cook_Info) -> success: bool
{
    success, material := json_parse_file(info.inPath, Material_Source);
    if !success
    {
        array_add(*info.errors, tprint("Failed to parse material file '%'", info.inPath));
        return false;
    }

    asset: MaterialAsset;
    asset.shader.id = HashAssetPath(material.shader);
    for material.albedos
    {
        texRef: Asset_Ref(TextureAsset);
        texRef.id = HashAssetPath(it);
        array_add(*asset.albedos, texRef);
    }

    builder: String_Builder;
    material_serialise(*asset, *builder);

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

#scope_file

#import "Basic";
#import "jaison";
#import "xxHash";
