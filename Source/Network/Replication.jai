Lerp_Func :: #type (out: *void, inA: *void, inB: *void, t: float32);

Lerp_Thunk :: struct(T: Type)
{
    proc :: (out: *void, inA: *void, inB: *void, t: float32)
    {
        (cast(*T)out).* = lerp((cast(*T)inA).*, (cast(*T)inB).*, t);
    };
}

Replicated_Property :: struct
{
    name:      string;
    lerpFunc:  Lerp_Func;
    id:        u32;
    type:      Type;
    offset:    s32;
    size:      s32;
    canMemcpy: bool;
    ownerAuth: bool;
}

Replicated_Property_Data :: struct
{
    data:      string;  // The actual data for the property, which is a raw byte array (stored as a string because it's convenient).
    dataIndex: u8;      // Index into the replicated property array for the entity.
}

LERP_STORAGE_SIZE :: 4;

Interp_Track :: struct
{
    times:     [LERP_STORAGE_SIZE]float64;
    data:      *u8;
    propIndex: u32;
    head:      u8;
    count:     u8;
}

init_entity_for_replication :: (entity: *Entity)
{
    replicatedProps := get_replicated_properties(entity);
    for replicatedProps
    {
        if it.lerpFunc != null
        {
            interpTrack: Interp_Track;
            interpTrack.data      = alloc(it.size * LERP_STORAGE_SIZE);
            interpTrack.propIndex = xx it_index;
            array_add(*entity.lerpTracks, interpTrack);
        }
    }
    array_resize(*entity.propHashes, get_replicated_properties(entity).count);
}

lerp_track_find :: (entity: *Entity, propIndex: u32) -> track: *Interp_Track
{
    for *entity.lerpTracks
    {
        if it.propIndex == propIndex
            return it;
    }
    return null;
}

lerp_track_write :: (track: *Interp_Track, data: *void, size: s32, time: float64)
{
    track.head = (track.head + 1) % LERP_STORAGE_SIZE;
    track.times[track.head] = time;
    memcpy(track.data + (track.head * size), data, size);
    track.count = min(track.count + 1, LERP_STORAGE_SIZE);
}

lerp_track_push :: (track: *Interp_Track, data: *void, size: s32, time: float64)
{
    if track.count > 0
    {
        last := track.times[track.head];
        // If there is at least one item in the track, and the time of that is later than the time we're 
        // trying to push, then we don't want to push it.
        if time <= last
            return;

        // After a long gap (value unchanged, so not sent), hold the old value until
        // just before the new one instead of interpolating across the whole gap.
        if time - last > NET_UPDATE_TIMESTEP * 2.5
            lerp_track_write(track, track.data + (track.head * size), size, time - NET_UPDATE_TIMESTEP);
    }

    lerp_track_write(track, data, size, time);
}

lerp_track_sample :: (entity: *Entity, track: *Interp_Track, property: *Replicated_Property, time: float64)
{
    if track == null || track.count == 0 // If no track or no samples, then we can't do anything.
        return;
    
    out := (cast(*u8)entity) + property.offset;

    // Initialise the index of the sample newer than our target time to the head of the track,
    // as that will always be the newest sample.
    newer := track.head;

    // Now go back through the track until we find the first sample older than our target time. Then we can sample between
    // the older and newer sample to get the interpolated value at the target time.
    for 0..track.count - 1
    {
        // Find the index N samples back from the head of the track, wrapping around if necessary.
        older := (track.head - it + LERP_STORAGE_SIZE) % LERP_STORAGE_SIZE;

        if track.times[older] <= time
        {
            // Older sample is older than our target time, so we've found where we need to sample.
            if older == newer
            {
                // If the older sample is the same as the newer sample, then we can't interpolate. This will happen if 
                // we haven't got a sample newer than what we're looking for.
                memcpy(out, track.data + (older * property.size), property.size);
                // if key_is_pressed(.K)
                //     log_core("newest sample is older than target time; diff = %", time - track.times[older]);
            }
            else
            {
                // We have two samples, so we can interpolate between them.
                t := (time - track.times[older]) / (track.times[newer] - track.times[older]);
                property.lerpFunc(out, track.data + (older * property.size), track.data + (newer * property.size), xx t);
            }
            return;
        }

        // If we haven't found an older sample yet, then the older sample becomes the newer sample for the next iteration.
        newer = older;
    }

    // if key_is_pressed(.K)
    //     log_core("All samples in the track are newer than the target time.");
    // If we get here, then all samples in the track are newer than our target time, so we just use the oldest sample.
    memcpy(out, track.data + (newer * property.size), property.size);
}

Add_Entity_Packet :: struct @Packet
{
    using #as packet: Packet;

    kind:              Entity_Kind;
    entityID:          Entity_ID;
    initialProperties: [..]Replicated_Property_Data;
    time:              float64; // The time at which this entity was replicated, used for interpolation.
}

handle_add_entity_packet :: (packet: *Add_Entity_Packet)
{
    entity := new_entity_in_container_by_kind(*g_Game.world.entities, packet.kind, packet.entityID);
    if entity == null
    {
        log_network_error("Received Add_Entity_Packet for entity % of kind % that couldn't be created", packet.entityID, packet.kind);
        return;
    }
    world_add_entity(*g_Game.world, entity);

    apply_property_data(entity, packet.initialProperties, packet.time, .Spawn);
}

free_add_entity_packet :: (packet: *Add_Entity_Packet)
{
    for packet.initialProperties
        free(it.data);
    array_free(packet.initialProperties);
}

Add_Entities_Packet :: struct @Packet
{
    using #as packet: Packet;

    entities: [..]Add_Entity_Packet;
}

handle_add_entities_packet :: (packet: *Add_Entities_Packet)
{
    for *packet.entities
        handle_add_entity_packet(it);
}

free_add_entities_packet :: (packet: *Add_Entities_Packet)
{
    for *packet.entities
        free_add_entity_packet(it);
    array_free(packet.entities);
}

Replicate_Properties_Entry :: struct
{
    entityID:   Entity_ID;
    properties: [..]Replicated_Property_Data;
};

Replicate_Properties_Packet :: struct @Packet
{
    using #as packet: Packet;

    entities: [..]Replicate_Properties_Entry;
    time:     float64; // The time at which this packet was constructed, used for interpolation.
}

Property_Source :: enum u8
{
    Spawn;
    FromHost;
    FromOwner;
}

handle_replicate_properties_packet :: (packet: *Replicate_Properties_Packet)
{
    source := Property_Source.FromHost;
    if g_CurrentLobby.isHost
        source = Property_Source.FromOwner;

    for packet.entities
    {
        entity := get_entity_from_container(*g_Game.world.entities, it.entityID);
        if entity == null
        {
            log_network_error("Received Replicate_Properties_Packet for entity % that doesn't exist", it.entityID);
            continue;
        }

        if source == .FromOwner && entity.owner == g_LocalSteamID
            continue;

        apply_property_data(entity, it.properties, packet.time, source);
    }
}

// mware(@todo @perf): We should use an arena allocator - or some other specialised allocator - for these packets.
free_replicate_properties_packet :: (packet: *Replicate_Properties_Packet)
{
    for packet.entities
    {
        for it.properties
            free(it.data);
        array_free(it.properties);
    }
    array_free(packet.entities);
}

Remove_Entity_Packet :: struct @Packet
{
    using #as packet: Packet;

    entityID: Entity_ID;
}

handle_remove_entity_packet :: (packet: *Remove_Entity_Packet)
{
    world_destroy_entity(*g_Game.world, packet.entityID);
}

free_remove_entity_packet :: (packet: *Remove_Entity_Packet)
{
    // Nothing to free for this packet type.
}

get_replicated_properties :: (entity: *Entity) -> []Replicated_Property
{
    #insert #run -> string
    {
        builder: String_Builder;

        append(*builder, "if entity.kind == {\n");    
        for 1..Entity_Types.count - 1
        {
            entType := Entity_Types[it];
            append(*builder, tprint("    case %; return %_Replicated_Properties;\n", EntityNameHash(tprint("%", entType)), entType));
        }
        append(*builder, "}\n");

        return builder_to_string(*builder);
    };

    return .[];
}

HashProperty :: (entity: *Entity, prop: *Replicated_Property) -> hash: u32
{
    return native_XXH32(cast(*u8)entity + prop.offset, xx prop.size, 0);
}

get_replication_data_for_entity :: (entity: *Entity, target: *[..]Replicated_Property_Data, $OnlyChanged: bool, $OwnedOnly: bool) -> bool
{
    replicatedProps := get_replicated_properties(entity);

    for *replicatedProps
    {
        #if OwnedOnly
        {
            if !it.ownerAuth || entity.owner != g_LocalSteamID
                continue;
        }

        #if OnlyChanged
        {
            // Hash the property value...
            hash := HashProperty(entity, it);

            // If it's different, we need to replicate it (and update the hash for next time).
            if entity.propHashes[it_index] == hash
                continue;

            entity.propHashes[it_index] = hash;
        }
        
        data: string;
        if it.canMemcpy
        {
            data = alloc_string(it.size);
            memcpy(data.data, cast(*u8)entity + it.offset, it.size);
        }
        else
        {
            serialisation: String_Builder;
            success := serialise_type(*serialisation, xx it.type, (cast(*u8)entity) + it.offset);
            if !success
            {
                log_network_error("Failed to serialise property % for entity %", it.name, entity.id);
                return false;
            }
            data = builder_to_string(*serialisation);
        }

        array_add(target, Replicated_Property_Data.{ 
            dataIndex = xx it_index,
            data = data,
        });
    }

    return true;
}

replicate_entity :: (entity: *Entity, packet: *Replicate_Properties_Packet, $OnlyChanged: bool, $OwnedOnly: bool = false) -> success: bool
{
    if !entity.replicated
        return false;
    
    entityEntry: Replicate_Properties_Entry;
    entityEntry.entityID = entity.id;

    if !get_replication_data_for_entity(entity, *entityEntry.properties, OnlyChanged, OwnedOnly)
        return false;

    if entityEntry.properties.count > 0
        array_add(*packet.entities, entityEntry);

    return true;
}

send_owned_state_to_host :: (entity: *Entity)
{
    if !g_ClockSynced
        return; // We won't sync until the clock is synced.

    packet := create_packet(Replicate_Properties_Packet);
    defer free_replicate_properties_packet(*packet);
    packet.time = NetworkTimeNow();

    if replicate_entity(entity, *packet, false, true) && packet.entities.count > 0
        send_packet_to_host(*packet, reliable = false);
}

serialise_asset_ref :: (out: *String_Builder, inRef: Asset_Ref($T)) -> success: bool
{
    ref := inRef;
    if ref.kind == .Resolved
    {
        if ref.asset
            ref = .{id = ref.asset.id, kind = .Unresolved};
        else
            ref = .{id = 0, kind = .Unresolved};
    }
    append(out, xx *ref.id, size_of(u64));
    return true;
}

deserialise_asset_ref :: (data: *string, outRef: *Asset_Ref($T), $Resolve: bool) -> success: bool
{
    if data.count < size_of(u64)
    {
        log_network_error("Failed to read Asset_Ref: data is too small to contain the id. There's only % bytes available, but % bytes are needed.", data.count, size_of(u64));
        return false;
    }

    id := ReadFromStr(data, u64);
    #if Resolve
        outRef.* = get_asset(T, id.*);
    else
        outRef.* = .{id = id.*, kind = .Unresolved};

    return true;
}

deserialise_asset_ref_dynamic :: (data: *string, outRef: *Asset_Ref(Asset), assetType: Type, $Resolve: bool) -> success: bool
{
    if data.count < size_of(u64)
    {
        log_network_error("Failed to read Asset_Ref: data is too small to contain the id. There's only % bytes available, but % bytes are needed.", data.count, size_of(u64));
        return false;
    }

    id := ReadFromStr(data, u64);
    #if Resolve
        outRef.* = get_asset_of_runtime_type(assetType, id.*);
    else
        outRef.* = .{id = id.*, kind = .Unresolved};

    return true;
}

serialise_type :: (out: *String_Builder, typeInfo: *Type_Info, in: *void) -> success: bool
{
    if typeInfo.type ==
    {
        // Primitive types can be appended directly to the output buffer.
        case .BOOL;    #through;
        case .ENUM;    #through;
        case .INTEGER; #through;
        case .FLOAT;
            append(out, cast(*u8) in, typeInfo.runtime_size);

        case .VARIANT;
            variantInfo: *Type_Info_Variant = xx typeInfo;
            serialise_type(out, variantInfo.variant_of, in);

        case .STRING;
            str := (cast(*string) in).*;
            write_length_prefixed_string_to_builder(out, str);

        case .STRUCT;
            structInfo: *Type_Info_Struct = xx typeInfo;
        
            // Some special cases.
            if structInfo.name ==
            {
                case "Asset_Ref";
                    return serialise_asset_ref(out, (cast(*Asset_Ref(Asset)) in).*);
            }

            // mware(@todo @robustness): Make this compatible with unions.
            for structInfo.members
            {
                if it.type.type == .TYPE continue; // Structs that define types within their scope will have a member of type TYPE, which we don't want to serialise.
                success := serialise_type(out, it.type, (cast(*u8)in) + it.offset_in_bytes);
                if !success
                    return false;
            }

        case .ARRAY;
            arrayInfo: *Type_Info_Array = xx typeInfo;
            elementTypeInfo := arrayInfo.element_type;
            if arrayInfo.array_type ==
            {
                case .FIXED;
                    for 0..arrayInfo.array_count - 1
                    {
                        success := serialise_type(out, elementTypeInfo, (cast(*u8)in) + (it * elementTypeInfo.runtime_size));
                        if !success
                            return false;
                    }
                case .RESIZABLE;
                    array := cast(*Resizable_Array) in;
                    append(out, xx *array.count, size_of(s64));
                    for 0..array.count - 1
                    {
                        success := serialise_type(out, elementTypeInfo, (cast(*u8)array.data) + (it * elementTypeInfo.runtime_size));
                        if !success
                            return false;
                    }
                case;
                    log_network_error("Unsupported array type in serialise_type: %", arrayInfo.array_type);
                    return false;
            }
        
        case;
            log_network_error("Unsupported type in serialise_type: %", typeInfo.type);
            return false;
    }

    return true;
}

deserialise_type :: (out: *void, typeInfo: *Type_Info, data: *string) -> success: bool
{
    if typeInfo.type ==
    {
        // Primitive types can be copied directly from the data string into the output.
        case .BOOL;    #through;
        case .ENUM;    #through;
        case .INTEGER; #through;
        case .FLOAT;
            if data.count < typeInfo.runtime_size
            {
                log_network_error("Failed to read %: data is too small to contain the data. There's only % bytes available, but % bytes are needed.", typeInfo.type, data.count, typeInfo.runtime_size);
                return false;
            }
            memcpy(out, data.data, typeInfo.runtime_size);
            Advance(data, typeInfo.runtime_size);

        case .VARIANT;
            variantInfo: *Type_Info_Variant = xx typeInfo;
            deserialise_type(out, variantInfo.variant_of, data);

        // Strings are stored length-prefixed.
        case .STRING;
            // The read function will do the advancing for us.
            // The data is copied, so we don't have to worry about the data being freed after this function returns.
            str := read_length_prefixed_string_from_data_copy(data);
            (cast(*string) out).* = str;

        case .STRUCT;
            structInfo: *Type_Info_Struct = xx typeInfo;

            // Some special cases.
            if structInfo.name ==
            {
                case "Asset_Ref";
                    assetType := find_param(structInfo, "Asset_Type", Type);
                    return deserialise_asset_ref_dynamic(data, out, assetType.*, true);
            }

            // mware(@todo @robustness): Make this compatible with unions.
            for structInfo.members
            {
                if it.type.type == .TYPE continue; // Structs that define types within their scope will have a member of type TYPE, which we don't want to serialise.
                success := deserialise_type(cast(*u8)out + it.offset_in_bytes, it.type, data);
                if !success
                    return false;
            }

        case .ARRAY;
            arrayInfo: *Type_Info_Array = xx typeInfo;
            elementTypeInfo := arrayInfo.element_type;
            if arrayInfo.array_type ==
            {
                case .FIXED;
                    for 0..arrayInfo.array_count - 1
                    {
                        success := deserialise_type((cast(*u8)out) + (it * elementTypeInfo.runtime_size), elementTypeInfo, data);
                        if !success
                            return false;
                    }
                case .RESIZABLE;
                    if data.count < size_of(s64)
                    {
                        log_network_error("Failed to read resizable array count: data is too small to contain the count. There's only % bytes available, but % bytes are needed.", data.count, size_of(s64));
                        return false;
                    }
                    count := ReadFromStr(data, s64);

                    // If the type is valid for direct replication, then we can check the size. 
                    // Otherwise, we don't know how much data is needed.
                    // mware(@todo): If we know the element type is valid for direct replication, then we can 
                    // import the array with a simple memcpy.
                    if type_is_valid_for_direct_replication(elementTypeInfo)
                    {
                        neededSize := count.* * elementTypeInfo.runtime_size;
                        if data.count < neededSize
                        {
                            log_network_error("Failed to read resizable array data: data is too small to contain the array. There's only % bytes available, but % bytes are needed.", data.count, neededSize);
                            return false;
                        }
                    }

                    array := cast(*Resizable_Array) out;
                    array.data = realloc(array.data, elementTypeInfo.runtime_size * count.*, elementTypeInfo.runtime_size * array.count);
                    // zero the new elements.
                    if count.* > array.count
                        memset((cast(*u8)array.data) + (array.count * elementTypeInfo.runtime_size), 0, (count.* - array.count) * elementTypeInfo.runtime_size);
                    array.count = count.*;
                    array.allocated = count.*;

                    for 0..array.count - 1
                    {
                        success := deserialise_type((cast(*u8)array.data) + (it * elementTypeInfo.runtime_size), elementTypeInfo, data);
                        if !success
                            return false;
                    }
                case;
                    log_network_error("Unsupported array type in deserialise_type: %", arrayInfo.array_type);
                    return false;
            }

        case;
            log_network_error("Unsupported type in deserialise_type: %", typeInfo.type);
            return false;
    }

    return true;
}

apply_property_data :: (entity: *Entity, propData: []Replicated_Property_Data, time: float64, source: Property_Source)
{
    replicatedProps := get_replicated_properties(entity);

    for propData
    {
        if it.dataIndex >= replicatedProps.count
        {
            log_network_error("Received property data for entity % with invalid property index % (max is %)", entity.id, it.dataIndex, replicatedProps.count - 1);
            continue;
        }

        prop: *Replicated_Property = *(replicatedProps[it.dataIndex]);

        if source == .FromOwner && !prop.ownerAuth
        {
            log_network_error("Received property data for entity % with property % that is not owner-authoritative, but the data was sent from the owner", entity.id, prop.name);
            continue;
        }

        // mware(@todo): We should avoid echoing back property data to the owner if it is owner-authoritative, as they are the ones providing the data!
        if source == .FromHost && prop.ownerAuth && entity.owner == g_LocalSteamID
            continue;
        
        // Apply the property data based on its type.
        if prop.lerpFunc != null
        {
            if it.data.count != prop.size
            {
                log_network_error("Received property data for entity % with invalid property size % (expected %)", entity.id, it.data.count, prop.size);
                continue;
            }

            // If the property is interpolated, we need to add it to the interpolation track.
            track := lerp_track_find(entity, it.dataIndex);
            if track == null
            {
                log_network_error("Received property data for entity % with interpolated property % but no interpolation track was found", entity.id, prop.name);
                continue;
            }

            lerp_track_push(track, it.data.data, prop.size, time);

            // If the source is spawning, then this is the first sample, meaning we need to also immediately apply the value.
            if source == .Spawn
                memcpy(cast(*u8)entity + prop.offset, it.data.data, prop.size);
        }
        else if prop.canMemcpy
        {
            if it.data.count != prop.size
            {
                log_network_error("Received property data for entity % with invalid property size % (expected %)", entity.id, it.data.count, prop.size);
                continue;
            }
            memcpy(cast(*u8)entity + prop.offset, it.data.data, prop.size);
        }
        else
        {
            dataCopy := it.data; // Copy the data string (but not the data itself), as deserialise_type will modify the string.
            success := deserialise_type(cast(*u8)entity + prop.offset, xx prop.type, *dataCopy);
            if !success
                log_network_error("Failed to deserialise property data for entity % property %", entity.id, prop.name);
            else if dataCopy.count != 0
                log_network_error("Deserialised property data for entity % property % but there is still % bytes left in the data!", entity.id, prop.name, dataCopy.count);
        }
    }
}

create_add_entity_packet :: (entity: *Entity) -> packet: Add_Entity_Packet
{
    packet := create_packet(Add_Entity_Packet);
    packet.kind     = entity.kind;
    packet.entityID = entity.id;
    packet.time     = NetworkTimeNow();
    props := get_replicated_properties(entity);
    get_replication_data_for_entity(entity, *packet.initialProperties, false, false);
    return packet;
}

replicate_current_world_state_to_member :: (member: *Lobby_Member)
{
    log_network("sending current state replication");

    // Make them load the map that we're on.
    mapPacket := create_packet(Map_Change_Packet);
    mapPacket.newMap = g_Game.world.currentMap;
    send_packet_to_steamid(*mapPacket, member.steamID);

    // Look for all entities that are not from the map but are replicated, and send them to the new member.
    container := *g_Game.world.entities;
    newEntsSyncPacket: Add_Entities_Packet = create_packet(Add_Entities_Packet);
    defer free_add_entities_packet(*newEntsSyncPacket);
    #insert #run -> string
    {
        builder: String_Builder;
        for 1..Entity_Types.count-1
            append(*builder, tprint("for *container.%_bucket\n  if it.replicated && !it.fromMap array_add(*newEntsSyncPacket.entities, create_add_entity_packet(it));\n", to_lower_copy(tprint("%", Entity_Types[it]))));

        str := builder_to_string(*builder);
        return str;
    };
    log_network("sending new entity sync packet to % with % entities", member.name, newEntsSyncPacket.entities.count);
    send_packet_to_steamid(*newEntsSyncPacket, member.steamID);

    // And look for all entities that are from the map that need to have their replicated properties synced.
    mapEntsSyncPacket: Replicate_Properties_Packet = create_packet(Replicate_Properties_Packet);
    mapEntsSyncPacket.time = NetworkTimeNow();
    defer free_replicate_properties_packet(*mapEntsSyncPacket);
    #insert #run -> string
    {
        builder: String_Builder;
        for 1..Entity_Types.count-1
            append(*builder, tprint("for *container.%_bucket\n  if it.replicated && it.fromMap replicate_entity(it, *mapEntsSyncPacket, false);\n", to_lower_copy(tprint("%", Entity_Types[it]))));

        str := builder_to_string(*builder);
        return str;
    };
    log_network("sending map entity sync packet to % with % entities", member.name, mapEntsSyncPacket.entities.count);
    send_packet_to_steamid(*mapEntsSyncPacket, member.steamID);
}

interpolate_entity :: (entity: *Entity, time: float64)
{
    repped := get_replicated_properties(entity);
    for *entity.lerpTracks
    {
        prop := *repped[it.propIndex];
        // if key_is_pressed(.K)
        //     log_network("Interpolating property % of entity % at time % (track has % samples, head is at %)", prop.name, entity.id, time, it.count, it.head);
        if (prop.ownerAuth && entity.owner == g_LocalSteamID)
        {
            // if key_is_pressed(.K)
            //     log_network("Skipping interpolation for owner-authoritative property % of entity % because we are the owner", prop.name, entity.id);
            continue; // Don't interpolate owner-authoritative properties for the owner.
        }
        if (!prop.ownerAuth || !entity.owner) && (g_CurrentLobby.isHost || g_CurrentLobby.lobbyID == 0)
        {
            // if key_is_pressed(.K)
            //     log_network("Skipping interpolation for host-authoritative property % of entity % because we are the host", prop.name, entity.id);
            continue; // Don't interpolate host-authoritative properties for the host.
        }
        lerp_track_sample(entity, it, prop, time);
    }
}

update_interpolated_replicated_values :: (world: *World, time: float64)
{
    container := *world.entities;
    #insert #run -> string
    {
        builder: String_Builder;
        for 1..Entity_Types.count-1
            append(*builder, tprint("for *ent: container.%_bucket\n  interpolate_entity(ent, time);\n", to_lower_copy(tprint("%", Entity_Types[it]))));

        str := builder_to_string(*builder);
        return str;
    };
}

#scope_file
