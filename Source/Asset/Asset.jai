#placeholder Asset_Loaders;
#placeholder Asset_Types;

Asset_Load_Info :: struct
{
    inPath:  string;
    relPath: string;
}

Asset_Loader :: #type (loadInfo: *Asset_Load_Info) -> processed: bool, success: bool;

Asset_Ref :: struct(Asset_Type: Type)
{
    union
    {
        id:    u64;         // Used before the asset is loaded, and to reference the asset in a serialized format.
        asset: *Asset_Type; // Used at runtime, after the asset has been loaded.
    }
}

operator ! :: inline (ref: Asset_Ref) -> bool
{
    return ref.asset == null;
}

Asset :: struct @Asset
{
    id: u64;
}

ModelAsset :: struct @Asset
{
    using #as asset: Asset;
    model:    Model;
    glMeshes: [..]Mesh;
}

TextureAsset :: struct @Asset
{
    using #as asset: Asset;

    texture: Texture;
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

#insert #run -> string
{
    builder: String_Builder;

    for Asset_Types
    {
        assetTypeSnake := pascal_case_to_snake_case(tprint("%", it));
        withoutSuffix := ifx ends_with(assetTypeSnake, "_asset") then slice(assetTypeSnake, 0, assetTypeSnake.count - 6) else assetTypeSnake;
        #if CODEGEN_DEBUG
            log_core("Generating asset loader for type: % (snake_case: %, without suffix: %)", it, assetTypeSnake, withoutSuffix);
        append(*builder, tprint("g_%s: Table(u64, %);", assetTypeSnake, it));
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

resolve_assets :: ()
{
    #insert #run -> string
    {
        builder: String_Builder;

        for Asset_Types
        {
            assetTypeSnake := pascal_case_to_snake_case(tprint("%", it));
            append(*builder, tprint("for *g_%s { resolve_asset_refs(it); }", assetTypeSnake));
        }

        str := builder_to_string(*builder);
        #if CODEGEN_DEBUG
            log_core("Generated code for Asset.jai:\n%");
        return str;
    };
}

resolve_asset_refs :: (asset: *$T)
{
    #insert #run -> string
    {
        typeInfo := type_info(T);
        builder: String_Builder;

        for typeInfo.members
        {
            if it.type.type ==
            {
                case .STRUCT;
                    memberStructInfo: *Type_Info_Struct = xx it.type;
                    if memberStructInfo.name != "Asset_Ref"
                        continue;
                    //append(*builder, tprint("log_core(\"Resolving asset reference for member %\");", it.name));
                    append(*builder, tprint("resolve_asset_ref(*asset.%);\n", it.name));
                case .ARRAY;
                    memberArrayInfo: *Type_Info_Array = xx it.type;
                    if memberArrayInfo.element_type.type != .STRUCT
                        continue;
                    elementStructInfo: *Type_Info_Struct = xx memberArrayInfo.element_type;
                    if elementStructInfo.name != "Asset_Ref"
                        continue;
                    //append(*builder, tprint("log_core(\"Resolving asset reference for member %\");", it.name));
                    append(*builder, tprint("for *asset.% resolve_asset_ref(it);\n", it.name));
            }
        }

        return builder_to_string(*builder);
    };
}

resolve_asset_ref :: (ref: *Asset_Ref($T)) -> success: bool
{
    if ref.id == 0
        return false;

    asset := get_asset(T, ref.id);
    if !asset
    {
        log_core_error("Failed to resolve asset reference for type % with id %", T, ref.id);
        ref.asset = null;
        return false;
    }

    ref.* = asset;
    return true;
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

HashAssetPathOr :: (path: string, fallback: string) -> u64 #expand
{
    return ifx path.count == 0 then HashAssetPath(fallback) else native_XXH64(path.data, xx path.count, ASSET_HASH_SEED);
}

HashAssetPath :: (path: string) -> u64 #expand
{
    return ifx path.count == 0 then 0 else native_XXH64(path.data, xx path.count, ASSET_HASH_SEED);
}

get_asset_from_path :: ($T: Type, path: string) -> Asset_Ref(T) #expand
{
    return get_asset(T, HashAssetPath(path));
}

get_asset :: ($T: Type, id: u64) -> Asset_Ref(T)
{
    #insert #run -> string
    {
        TEMPLATE :: #string END
        asset := table_find_pointer(*g_(n)s, id);
        if !asset
            log_core_error("Asset of type % with id % not found", T, id);
        return .{asset = asset};
        END

        out := replace(TEMPLATE, "(n)", pascal_case_to_snake_case(tprint("%", T)));
        if CODEGEN_DEBUG
            log_core("Generated get_asset code for type %:\n%", T, out);
        return out;
    };
}

get_asset_of_runtime_type :: (type: Type, id: u64) -> Asset_Ref(Asset)
{
    #insert #run -> string
    {
        builder: String_Builder;

        append(*builder, "if type ==\n{\n");

        for Asset_Types
        {
            assetTypeSnake := pascal_case_to_snake_case(tprint("%", it));
            append(*builder, tprint("case %; return cast,force(Asset_Ref(Asset)) get_asset(%, id);\n", it, it));
        }

        append(*builder, "}\n");

        str := builder_to_string(*builder);
        #if CODEGEN_DEBUG
            log_core("Generated code for Asset.jai:\n%");
        return str;
    };

    return .{id = 0, asset = null};
}

add_asset_with_path :: (path: string, asset: *$T) #expand
{
    // log("Registering asset of type % with path '%'", T, path);
    id := HashAssetPath(path);
    asset.id = id;
    add_asset(id, asset);
}

add_asset :: (id: u64, asset: *$T)
{
    // log("Registering asset of type % with id '%'", T, id);
    #insert #run -> string
    {
        TEMPLATE :: #string END
        table_add(*g_%s, id, asset);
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

    textureAsset: TextureAsset;
    success := texture_load(loadInfo.inPath, *textureAsset.texture);
    if !success
    {
        log_core_error("Failed to load texture: %", loadInfo.inPath);
        return true, false;
    }
    add_asset_with_path(loadInfo.relPath, *textureAsset);
    // log_core("Loaded texture: %, id: %", loadInfo.relPath, textureAsset.id);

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
    // log_core("Loaded image: % (width: %, height: %, channels: %, size: % bytes)", loadInfo.relPath, imageAsset.width, imageAsset.height, imageAsset.channels, imageAsset.data.count);

    add_asset_with_path(loadInfo.relPath, *imageAsset);

    return true, true;
} @AssetLoader

process_shader :: (loadInfo: *Asset_Load_Info) -> processed: bool, success: bool
{
    if path_extension(loadInfo.inPath) != "tsh"
        return false, false;

    asset: ShaderAsset;
    success, shader := shader_load_from_path(loadInfo.inPath);
    if !success
    {
        log_core_error("Failed to load shader: %", loadInfo.inPath);
        return true, false;
    }
    asset.shader = shader;

    add_asset_with_path(loadInfo.relPath, *asset);

    return true, true;
} @AssetLoader

process_model :: (loadInfo: *Asset_Load_Info) -> processed: bool, success: bool
{
    if path_extension(loadInfo.inPath) != "tmdl"
        return false, false;

    model: ModelAsset;
    success, error := load_model_from_file(*model.model, loadInfo.inPath);
    if !success
    {
        log_core_error("Failed to load model: %", error);
        return true, false;
    }

    // Then load the meshes of the model onto the GPU.
    model.glMeshes = load_meshes_from_model(*model.model);

    add_asset_with_path(loadInfo.relPath, *model);

    return true, true;
} @AssetLoader

unload_asset :: (asset: *Asset) 
{
    // Empty.
}

unload_model_asset :: (asset: *ModelAsset)
{
    free_mesh_array(asset.glMeshes);
    free_model(*asset.model);
}

unload_texture_asset :: (asset: *TextureAsset)
{
    texture_free(*asset.texture);
}

unload_image_asset :: (asset: *ImageAsset)
{
    stbi_image_free(asset.data.data);
}

unload_shader_asset :: (asset: *ShaderAsset)
{
    shader_free(*asset.shader);
}

ASSET_HASH_SEED :: 0x4D454F57; // hex for "MEOW"!

#scope_file

#import "File_Utilities";
#import "File";
#import "Hash_Table";
#import "jaison";
#import "stb_image";
#import "Utility";
#import "String";
#import "xxHash";
