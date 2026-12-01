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
    entityCount: u32;
}

Map_Entity_Header :: struct
{
    kind: u32;
    propertyCount: u32;
}

Map_Brush :: struct
{

}

Map_Entity_Property :: struct
{
    key: string;
    value: string;
}

Map_Entity :: struct
{
    kind: Entity_Kind;
    properties: [..]Map_Entity_Property;
}

Map_Brush_Physics :: struct
{
    hull: *b3HullData;
    body: Physics_Body;
}

MapEntity :: struct @Entity @FGDIgnore
{
    using #as  primEntity: PrimitiveEntity;

    map: Asset_Ref(MapAsset);
    brushPhysics: [..]Map_Brush_Physics;
    
    render = (e: *Entity, renderer: *Renderer)
    {
        map := cast(*MapEntity) e;

        for *map.map.asset.worldGlMeshes
        {
            draw_mesh(renderer, it, *map.transform, map.map.asset.worldMaterials[it.materialIndex].asset);
        }
    };

    destroy = (e: *Entity)
    {
        map := cast(*MapEntity) e;

        for *map.brushPhysics
        {
            physics_body_destroy(it.body);
            b3DestroyHull(it.hull);
        }

        array_free(map.brushPhysics);
    };
}

map_entity_add_static_physics :: (e: *MapEntity)
{
    for e.map.asset.worldBrushes.objects
    {
        bodyDef := b3DefaultBodyDef();
        bodyDef.type = .staticBody;
        bodyDef.position = .{0, 0, 0}; // The offset is baked into the vertices of the hull, so we don't need to offset the body.
        body := b3CreateBody(e.world.physics.physWorld, *bodyDef);

        if !physics_body_valid(xx body)
        {
            log_core_error("Failed to create physics body for map brush %", it_index);
            continue;
        }

        verts: [..]b3Vec3;
        defer array_free(verts);
        array_resize(*verts, it.vertices.count);
        for *it.vertices
        {
            verts[it_index] = vec3_to_b3Vec3(it.position);
        }

        hull := b3CreateHull(verts.data, xx verts.count, xx verts.count);
        if !hull
        {
            log_core_error("Failed to create physics hull for map brush %", it_index);
            physics_body_destroy(xx body);
            continue;
        }

        shapeDef := b3DefaultShapeDef();
        shapeDef.density = 1.0;
        b3CreateHullShape(body, *shapeDef, hull);

        array_add(*e.brushPhysics, Map_Brush_Physics.{hull = hull, body = xx body});
    }
}

MAP_TO_TREMBLE_SCALE :: 0.1;
TREMBLE_TO_MAP_SCALE :: 1 / MAP_TO_TREMBLE_SCALE;

MapCoordToTrembleCoord :: (coord: Vector3) -> Vector3 #expand
{
    return .{coord.x * MAP_TO_TREMBLE_SCALE, coord.z * MAP_TO_TREMBLE_SCALE, -coord.y * MAP_TO_TREMBLE_SCALE};
}

MapAngleToTrembleAngle :: (angle: float) -> Vector3 #expand
{
    return .{0, angle - 90, 0};
}

map_entity_get_property :: (props: [..]Map_Entity_Property, key: string) -> found: bool, value: string
{
    for *props
    {
        if it.key == key
        return true, it.value;
    }

    return false, "";
}

load_map_asset :: (using map: *MapAsset, path: string) -> success: bool, error: string
{
    data := read_entire_file(path);
    if !data.data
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
    matDataSize := header.materialCount * size_of(Asset_Ref(MaterialAsset));
    memcpy(map.worldMaterials.data, data.data, matDataSize);
    Advance(*data, matDataSize);

    array_resize(*map.entities, header.entityCount);
    for *map.entities
    {
        if data.count < size_of(Map_Entity_Header)
            return false, tprint("Map file is too small for entity header, needs % bytes, got % bytes.", size_of(Map_Entity_Header), data.count);

        entityHeader := ReadFromStr(*data, Map_Entity_Header);
        it.kind = cast(Entity_Kind) entityHeader.kind;

        array_resize(*it.properties, entityHeader.propertyCount);
        for *it.properties
        {
            it.key   = read_length_prefixed_string_from_data_copy(*data);
            it.value = read_length_prefixed_string_from_data_copy(*data);
        }
    }

    success, error, data= := load_model(*map.worldBrushes, data);
    if !success
        return false, error;

    return true, "";
}

write_map_asset :: (using map: *MapAsset, path: string) -> success: bool, error: string
{
    builder: String_Builder;

    header := Map_File_Header.{magic = MAP_MAGIC, materialCount = xx map.worldMaterials.count, entityCount = xx map.entities.count};
    append(*builder, xx *header, size_of(Map_File_Header));

    matDataSize := size_of(Asset_Ref(MaterialAsset)) * map.worldMaterials.count;
    append(*builder, xx map.worldMaterials.data, matDataSize);

    for *map.entities
    {
        entityHeader := Map_Entity_Header.{kind = xx it.kind, propertyCount = xx it.properties.count};
        append(*builder, xx *entityHeader, size_of(Map_Entity_Header));

        for it.properties
        {
            write_length_prefixed_string_to_builder(*builder, it.key);
            write_length_prefixed_string_to_builder(*builder, it.value);
        }
    }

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
    for *map.entities
    {
        for *it.properties
        {
            free(it.key);
            free(it.value);
        }
        array_free(it.properties);
    }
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

find_property_in_struct :: (structInfo: *Type_Info_Struct, key: string) -> found: bool, memberInfo: *Type_Info_Struct_Member
{
    for *structInfo.members
    {
        if it.name == key
            return true, it;

        if it.flags & .AS
        {
            subStructInfo := cast(*Type_Info_Struct) it.type;
            found, memberInfo := find_property_in_struct(subStructInfo, key);
            if found
                return true, memberInfo;
        }
    }

    return false, null;
}

set_property_by_string :: (ptr: *void, type: *Type_Info, offset: s64, value: string) -> success: bool
{
    if type.type ==
    {
        case .STRING;
            (cast(*string) (cast(*u8) ptr + offset)).* = value;
            return true;
        case .STRUCT;
            subStructInfo := cast(*Type_Info_Struct) type;
            if subStructInfo.name == "Asset_Ref"
            {
                assetPath := path_strip_extension(value);
                id := HashAssetPath(assetPath);
                assetType := find_param(subStructInfo, "Asset_Type", Type);
                (cast(*Asset_Ref(Asset)) (cast(*u8) ptr + offset)).* = get_asset_of_runtime_type(assetType.*, id);
                return true;
            }
            log_core_error("Trying to set property of type struct \"%\", but we don't know how to set it", subStructInfo.name);
        case .ARRAY;
            arrayInfo := cast(*Type_Info_Array) type;
            // old_count := array.count;
            // if old_count == new_count return;
            // array.data = cast(*T) realloc(array.data, new_count * size_of(T), array.count * size_of(T));
            // array.count = new_count;
            // #if initialize  init_range(array.data, old_count, new_count);

            values := split(value, #char ";",, temp);
            // Process the values and set the array elements accordingly.
            if arrayInfo.array_type ==
            {
                case .VIEW;
                    log_core_error("Trying to set property of type array view, but we don't know how to set it");
                case .RESIZABLE;
                    array := cast(*Resizable_Array) (cast(*u8) ptr + offset);
                    if array.count != values.count
                    {
                        array.data = realloc(array.data, 
                            values.count * arrayInfo.element_type.runtime_size, 
                            array.count * arrayInfo.element_type.runtime_size);
                        array.count = values.count;
                    }

                    for 0..values.count-1
                    {
                        if !set_property_by_string(array.data + it * arrayInfo.element_type.runtime_size, arrayInfo.element_type, 0, values[it])
                            return false;
                    }

                    return true;
                case .FIXED;
                    log_core_error("Trying to set property of type array fixed, but we don't know how to set it");
            }

        case;
            log_core_error("Trying to set property of type %, but we don't know how to set it", type.type);
    }

    return false;
}

set_property_by_name_and_string :: (ent: *Entity, key: string, value: string) -> success: bool
{
    entType := get_entity_kind_type(ent.kind);
    structInfo := cast(*Type_Info_Struct) entType;

    if !structInfo
    {
        log_core_error("Could not get struct info for entity of kind '%'", ent.kind);
        return false;
    }

    if structInfo.type != .STRUCT
    {
        log_core_error("Entity of kind '%' is not a struct type! (it was a %)", ent.kind, structInfo.type);
        return false;
    }

    found, memberInfo := find_property_in_struct(structInfo, key);
    if !found
    {
        log_core_error("Entity of kind '%' does not have a property named '%'", ent.kind, key);
        return false;
    }

    return set_property_by_string(ent, memberInfo.type, memberInfo.offset_in_bytes, value);
}

parse_map_vec3 :: (str: string) -> vec3: Vector3, success: bool
{
    parts := split(str, #char " ",, temp);

    if parts.count != 3
        return Vector3.{0, 0, 0}, false;

    success := true;
    vec3: Vector3;
    vec3.x = string_to_float(parts[0]);
    vec3.y = string_to_float(parts[1]);
    vec3.z = string_to_float(parts[2]);

    return vec3, success;
}

// mware(@todo): Bad things here;
// - I don't like that we have hardcoded special case properties.
// - I don't like how we set the transform position, and the pyramid of ifs and special cases.
// I think we need some way to define extra mappings from map entity property keys to entity struct members, and include a way to
// allow nested struct members to be set. So for example, we could set "origin" to "transform.position", and "angle" to "transform.rotation.y".
open_map :: (world: *World, map: Asset_Ref(MapAsset)) -> success: bool
{
    world_destroy_all_entities(world);

    mapEnt := cast(*MapEntity) new_entity_in_container(*world.entities, MapEntity);
    mapEnt.world = world;
    mapEnt.map = map;

    for map.asset.entities
    {
        if it.kind == #run EntityNameHash("worldspawn")
            continue;

        ent := new_entity_in_container_by_kind(*world.entities, it.kind);
        ent.world = world;
        if !ent
        {
            log_core_error("Failed to create entity of kind '%' for map", it.kind);
            continue;
        }

        for *it.properties
        {
            if it.key == "classname" || it.key == "targetname"
                continue;
            
            if it.key == "origin" || it.key == "angle"
            {
                // Special case for origin. We look for transform and set the position if it exists.
                found, memberInfo := find_property_in_struct(cast(*Type_Info_Struct)get_entity_kind_type(ent.kind), "transform");
                if found && memberInfo.type.type == .STRUCT
                {
                    transformInfo := cast(*Type_Info_Struct) memberInfo.type;
                    if it.key == "origin"
                    {
                        found, positionMemberInfo := find_property_in_struct(transformInfo, "position");
                        if found && positionMemberInfo.type == xx Vector3
                        {
                            vec, success := parse_map_vec3(it.value);
                            if success
                            {
                                vec = MapCoordToTrembleCoord(vec);
                                vecPtr := (cast(*Vector3) (cast(*u8) ent + memberInfo.offset_in_bytes + positionMemberInfo.offset_in_bytes));
                                vecPtr.* = vec;
                            }
                            else
                                log_core_error("Failed to parse origin value '%' for entity of kind '%'", it.value, ent.kind);
                        }
                        else
                            log_core_error("Entity of kind '%' has a transform struct, but it does not have a position member", ent.kind);
                    }
                    else if it.key == "angle"
                    {
                        found, rotationMemberInfo := find_property_in_struct(transformInfo, "rotation");
                        if found && rotationMemberInfo.type == xx Vector3
                        {
                            angle := string_to_float(it.value);
                            vec := MapAngleToTrembleAngle(angle);
                            vecPtr := (cast(*Vector3) (cast(*u8) ent + memberInfo.offset_in_bytes + rotationMemberInfo.offset_in_bytes));
                            vecPtr.* = vec;
                        }
                        else
                            log_core_error("Entity of kind '%' has a transform struct, but it does not have a rotation member", ent.kind);
                    }
                }
                else
                    log_core_error("Entity of kind '%' does not have a transform struct, so we cannot set its origin", ent.kind);
                continue;
            }

            if !set_property_by_name_and_string(ent, it.key, it.value)
                log_core_error("Failed to set property '%' to '%' on entity of kind '%'", it.key, it.value, ent.kind);
        }
    }

    map_entity_add_static_physics(mapEnt);

    return true;
}

MAP_MAGIC : u32 : 0x544D4150; // "TMAP"

#scope_file

#import "Basic";
#import "jai-box3d";
#import "File";
#import "Hash_Table";
#import "String";
