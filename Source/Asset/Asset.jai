Asset_Loader :: #type (path: string) -> processed: bool, success: bool;

#placeholder Asset_Loaders;
#placeholder Asset_Types;

Unload_Function :: #type (asset: *Asset);

Asset :: struct @Asset
{
    name: string;
}

ModelAsset :: struct @Asset
{
    using #as asset: Asset;
}

TextureAsset :: struct @Asset
{
    using #as asset: Asset;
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
    }

    str := builder_to_string(*builder);
    #if CODEGEN_DEBUG
        log_core("Generated code for Asset.jai:\n%");
    return str;
};

unload_material_asset :: (asset: *MaterialAsset)
{
    array_free(asset.textures);
}

unload_shader_asset :: (asset: *ShaderAsset)
{
    free_shader(*asset.shader);
}

// For this game, we're just going to load all of the assets on load, and have them all in memory.
// In a more complex game, we would want to load assets on demand, and unload them when they are no longer needed.
// So, we'll go through our content directory, and for each file, run an asset loader for that file type.
load_assets :: (contentDir: string = "Content")
{
    visit_files(contentDir, true, null, (info: *File_Visit_Info, _: *void)
    {
        for Asset_Loaders
        {
            processed, success := it(info.full_name);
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
}

process_texture :: (path: string) -> processed: bool, success: bool
{
    if path_extension(path) != "png"
        return false, false;

    return true, true;
} @AssetLoader

process_image :: (path: string) -> processed: bool, success: bool
{
    if path_extension(path) != "png"
        return false, false;

    return true, true;
} @AssetLoader

process_shader :: (path: string) -> processed: bool, success: bool
{
    if path_extension(path) != "tsh"
        return false, false;

    success, shader := load_shader(path);
    if !success
    {
        log_core_error("Failed to load shader: %", path);
        return true, false;
    }

    return true, true;
} @AssetLoader

process_model :: (path: string) -> processed: bool, success: bool
{
    if path_extension(path) != "tmdl"
        return false, false;

    model: Model;
    success, error := load_model(*model, path);
    if !success
    {
        log_core_error("Failed to load model: %", error);
        return true, false;
    }

    return true, true;
} @AssetLoader

#scope_file

#import "File_Utilities";
#import "File";
#import "Hash_Table";
#import "jaison";
#import "stb_image";
#import "Utility";
#import "String";
