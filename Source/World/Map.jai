MapAsset :: struct @Asset
{
    using #as asset: Asset;

    worldBrushes: Model;
    worldMeshes:  [..]Mesh;
    entities:     [..]Map_Entity;
}

Map_Brush :: struct
{

}

Map_Entity :: struct
{

}

MapEntity :: struct @Entity
{
    using #as  primEntity: PrimitiveEntity;

    map: Asset_Ref(MapAsset);

    transform = .{rotation = .{-90, 0, 0}};

    render = (e: *Entity, renderer: *Renderer)
    {
        map := cast(*MapEntity) e;

        for *map.map.asset.worldMeshes
        {
            draw_mesh(renderer, it, *map.transform, null);
        }
    };
}
 
load_map_asset :: (using map: *MapAsset, path: string) -> success: bool, error: string
{
    data := read_entire_file(path);
    if !data
    {
        log_core_error("Failed to read map file '%'", path);
        return false, "Failed to read map file";
    }
    defer free(data);
    
    success, error := load_model_from_file(*map.worldBrushes, path);
    if !success
        return false, error;

    return true, "";
}

write_map_asset :: (using map: *MapAsset, path: string) -> success: bool, error: string
{
    builder: String_Builder;

    serialize_model(*map.worldBrushes, (userData: *void, data: *void, size: s64) -> bool {
        builder := cast(*String_Builder) userData;
        append(builder, cast(*u8) data, size);
        return true;
    }, cast(*void) *builder);

    write_entire_file(path, *builder);
    
    return true, "";
}

unload_map_asset :: (using map: *MapAsset)
{
    free_model(*map.worldBrushes);
    free_mesh_array(map.worldMeshes);
}

process_map :: (loadInfo: *Asset_Load_Info) -> processed: bool, success: bool
{
    if path_extension(loadInfo.inPath) != "tmap"
        return false, false;

    mapAsset: MapAsset;

    success, error := load_map_asset(*mapAsset, loadInfo.inPath);
    if !success
    {
        log_core_error("Failed to load map asset '%': %", loadInfo.inPath, error);
        return true, false;
    }

    mapAsset.worldMeshes = load_meshes_from_model(*mapAsset.worldBrushes);
    log_core("Loaded % meshes from map '%'", mapAsset.worldMeshes.count, loadInfo.inPath);

    add_asset_with_path(loadInfo.relPath, *mapAsset);

    return true, true;
} @AssetLoader

#scope_file

#import "Basic";
#import "File";
