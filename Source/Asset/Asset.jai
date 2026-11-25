#placeholder Asset_Loaders;
#placeholder Asset_Types;

Asset_Load_Info :: struct
{
    inPath:  string;
    relPath: string;
}

Asset_Loader :: #type (loadInfo: *Asset_Load_Info) -> processed: bool, success: bool;

Asset :: struct @Asset
{
    name: string;
}

ModelAsset :: struct @Asset
{
    using #as asset: Asset;
    model: Model;
}

TextureAsset :: struct @Asset
{
    using #as asset: Asset;
}

ImageAsset :: struct @Asset
{
    using #as asset: Asset;
    width: s32;
    height: s32;
    channels: s32;
    data: [..]u8;
}

ShaderAsset :: struct @Asset
{
    using #as asset: Asset;
    shader: Shader;
}

MaterialAsset :: struct @Asset
{
    using #as asset: Asset;
    shader: *ShaderAsset;
    textures: [..]*TextureAsset;
}

#insert #run -> string
{
    builder: String_Builder;

    for Asset_Types
    {
        assetTypeSnake := pascal_case_to_snake_case(tprint("%", it));
        withoutSuffix := ifx ends_with(assetTypeSnake, "_asset") then slice(assetTypeSnake, 0, assetTypeSnake.count - 6) else assetTypeSnake;
        #if CODEGEN_DEBUG
            log_core("Generating asset loader for type: % (snake_case: %, without suffix: %)", it, assetTypeSnake, withoutSuffix);
        append(*builder, tprint("g_%s: Table(string, %);", assetTypeSnake, it));
    }

    str := builder_to_string(*builder);
    #if CODEGEN_DEBUG
        log_core("Generated code for Asset.jai:\n%");
    return str;
};

// For this game, we're just going to load all of the assets on load, and have them all in memory.
// In a more complex game, we would want to load assets on demand, and unload them when they are no longer needed.
// So, we'll go through our content directory, and for each file, run an asset loader for that file type.
load_assets :: ($ContentDir: string = "Content")
{
    visit_files(ContentDir, true, null, (info: *File_Visit_Info, _: *void)
    {
        ext, found := path_extension(info.full_name);
        relPath := slice(info.full_name, ContentDir.count + 1, info.full_name.count - ContentDir.count - 1 - ext.count - 1);
        loadInfo: Asset_Load_Info = .{inPath = info.full_name, relPath = relPath};

        for Asset_Loaders
        {
            processed, success := it(*loadInfo);
            if processed
            {
                if !success
                    log_core_error("Failed to load asset: %", info.full_name);
                return;
            }
        }

        log_core_error("No asset loader found for file: %", info.full_name);
    });
}

unload_assets :: ()
{
    #insert #run -> string
    {
        builder: String_Builder;

        for Asset_Types
        {
            assetTypeSnake := pascal_case_to_snake_case(tprint("%", it));
            append(*builder, tprint("for *g_%s { unload_%(it); }", assetTypeSnake, assetTypeSnake));
            append(*builder, tprint("table_reset(*g_%s);", assetTypeSnake));
        }

        str := builder_to_string(*builder);
        #if CODEGEN_DEBUG
            log_core("Generated code for Asset.jai:\n%");
        return str;
    };
}

get_asset :: ($T: Type, name: string) -> *T
{
    #insert #run -> string
    {
        TEMPLATE :: #string END
        asset := table_find_pointer(*g_(n)s, name);
        if !asset
            log_core_error("Asset of type % with name '%' not found", T, name);
        return asset;
        END

        out := replace(TEMPLATE, "(n)", pascal_case_to_snake_case(tprint("%", T)));
        if CODEGEN_DEBUG
            log_core("Generated get_asset code for type %:\n%", T, out);
        return out;
    };
}

add_asset :: (name: string, asset: *$T)
{
    #insert #run -> string
    {
        TEMPLATE :: #string END
        table_add(*g_%s, name, asset);
        END

        out := tprint(TEMPLATE, pascal_case_to_snake_case(tprint("%", T)));
        if CODEGEN_DEBUG
            log_core("Generated add_asset code for type %:\n%", T, out);
        return out;
    };
}

process_texture :: (loadInfo: *Asset_Load_Info) -> processed: bool, success: bool
{
    if path_extension(loadInfo.inPath) != "ttex"
        return false, false;

    return true, true;
} @AssetLoader

process_image :: (loadInfo: *Asset_Load_Info) -> processed: bool, success: bool
{
    if path_extension(loadInfo.inPath) != "timg"
        return false, false;

    imageAsset: ImageAsset;
    imageAsset.data.data = stbi_load(to_c_string(loadInfo.inPath,, temp), *imageAsset.width, *imageAsset.height, *imageAsset.channels, 0);
    if (!imageAsset.data.data)
    {
        log_core_error("Failed to load image: %", loadInfo.inPath);
        return true, false;
    }

    imageAsset.data.count = imageAsset.width * imageAsset.height * imageAsset.channels;
    log_core("Loaded image: % (width: %, height: %, channels: %, size: % bytes)", loadInfo.relPath, imageAsset.width, imageAsset.height, imageAsset.channels, imageAsset.data.count);

    add_asset(loadInfo.relPath, *imageAsset);

    return true, true;
} @AssetLoader

process_shader :: (loadInfo: *Asset_Load_Info) -> processed: bool, success: bool
{
    if path_extension(loadInfo.inPath) != "tsh"
        return false, false;

    success, shader := load_shader(loadInfo.inPath);
    if !success
    {
        log_core_error("Failed to load shader: %", loadInfo.inPath);
        return true, false;
    }

    return true, true;
} @AssetLoader

process_model :: (loadInfo: *Asset_Load_Info) -> processed: bool, success: bool
{
    if path_extension(loadInfo.inPath) != "tmdl"
        return false, false;

    model: ModelAsset;
    success, error := load_model(*model.model, loadInfo.inPath);
    if !success
    {
        log_core_error("Failed to load model: %", error);
        return true, false;
    }

    add_asset(loadInfo.relPath, *model);

    return true, true;
} @AssetLoader

unload_asset :: (asset: *Asset) 
{
    // Empty.
}

unload_model_asset :: (asset: *ModelAsset)
{
    free_model(*asset.model);
}

unload_texture_asset :: (asset: *TextureAsset)
{
    // mware(@todo)
}

unload_image_asset :: (asset: *ImageAsset)
{
    stbi_image_free(asset.data.data);
}

unload_shader_asset :: (asset: *ShaderAsset)
{
    free_shader(*asset.shader);
}

unload_material_asset :: (asset: *MaterialAsset)
{
    array_free(asset.textures);
}

#scope_file

#import "File_Utilities";
#import "File";
#import "Hash_Table";
#import "jaison";
#import "stb_image";
#import "Utility";
#import "String";
