MapAsset :: struct @Asset
{
    using #as asset: Asset;

    brushMeshes: [..]Mesh;
    entities:    [..]Map_Entity;
}

Map_Brush :: struct
{

}

Map_Entity :: struct
{
    
}
 
load_map_asset :: (using map: *MapAsset, path: string) -> bool
{
    data := read_entire_file(path);
    if !data
    {
        log_core_error("Failed to read map file '%'", path);
        return false;
    }

    return true;
}

write_map_asset :: (using map: *MapAsset, path: string) -> bool
{
    builder: String_Builder;
    
    return true;
}

unload_map_asset :: (using map: *MapAsset)
{
    free_mesh_array(map.brushMeshes);
}

#scope_file
