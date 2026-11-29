MapAsset :: struct @Asset
{
    using #as asset: Asset;

    worldBrushes:   Model;
    worldGlMeshes:  [..]Mesh;
    worldMaterials: [..]Asset_Ref(MaterialAsset);
    entities:       [..]Map_Entity;
}

Map_File_Header :: struct
{
    magic: u32;
    materialCount: u32;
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
    
    render = (e: *Entity, renderer: *Renderer)
    {
        map := cast(*MapEntity) e;

        for *map.map.asset.worldGlMeshes
        {
            draw_mesh(renderer, it, *map.transform, map.map.asset.worldMaterials[it.materialIndex].asset);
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
    originalData := data;
    defer free(originalData);

    if data.count < size_of(Map_File_Header)
        return false, tprint("Map file is too small for header, needs % bytes, got % bytes.", size_of(Map_File_Header), data.count);

    header := ReadFromStr(*data, Map_File_Header);
    if header.magic != MAP_MAGIC
        return false, tprint("Map file does not have the correct magic number; was %, expected %.", header.magic, MAP_MAGIC);
    
    // mware(@todo): Safety check size
    array_resize(*map.worldMaterials, header.materialCount);
    memcpy(map.worldMaterials.data, data.data, header.materialCount * size_of(Asset_Ref(MaterialAsset)));
    Advance(*data, header.materialCount * size_of(Asset_Ref(MaterialAsset)));
    
    success, error, data= := load_model(*map.worldBrushes, data);
    if !success
        return false, error;

    return true, "";
}

write_map_asset :: (using map: *MapAsset, path: string) -> success: bool, error: string
{
    builder: String_Builder;

    header := Map_File_Header.{magic = MAP_MAGIC, materialCount = xx map.worldMaterials.count};
    log("header: %", header);
    append(*builder, xx *header, size_of(Map_File_Header));

    for *map.worldMaterials
        append(*builder, xx *it.id, size_of(Asset_Ref(MaterialAsset)));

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
    free_mesh_array(map.worldGlMeshes);
    array_free(map.worldMaterials);
    array_free(map.entities);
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

    mapAsset.worldGlMeshes = load_meshes_from_model(*mapAsset.worldBrushes);
    log_core("Loaded % meshes from map '%'", mapAsset.worldGlMeshes.count, loadInfo.inPath);

    add_asset_with_path(loadInfo.relPath, *mapAsset);

    return true, true;
} @AssetLoader

MAP_MAGIC : u32 : 0x544D4150; // "TMAP"

#scope_file

#import "Basic";
#import "File";
