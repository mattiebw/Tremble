#placeholder Packet_Types;

Packet_Type :: enum u8
{
    Invalid :: 0;

    #insert -> string
    {
        builder: String_Builder;
        for Packet_Types
            append(*builder, tprint("   % :: %;\n", it, it_index + 1));

        str := builder_to_string(*builder);
        #if CODEGEN_DEBUG log("Generated Packet_Type enum: %", str);
        return str;
    }
}

Packet :: struct
{
    type: Packet_Type;
}

Handshake_Packet :: struct @Packet
{
    using #as base: Packet;
    sourceId: u64;
}

handle_handshake_packet :: (packet: *Handshake_Packet)
{
    log_network("Received handshake packet from %", packet.sourceId);
}

Map_Change_Packet :: struct @Packet
{
    using #as base: Packet;

    newMap: Asset_Ref(MapAsset);
}

handle_map_change_packet :: (packet: *Map_Change_Packet)
{
    if !packet.newMap
    {
        log_network_error("Received map change packet with invalid map reference.");
        return;
    }

    world_open_map(*g_Game.world, packet.newMap);
}

Lobby_Disband_Packet :: struct @Packet
{
    using #as base: Packet;
}

handle_lobby_disband_packet :: (packet: *Lobby_Disband_Packet)
{
    log_network("Received lobby disband packet.");
    lobby_leave();
    // mware(@todo @temp): Just load the opening map for now.
    world_change_map(*g_Game.world, get_asset_from_path(MapAsset, "Maps/TexturedTest"));
}

send_message_to_steamid :: (steamID: u64, message: string, reliable: bool = true) -> bool
{
    identity: SteamNetworkingIdentity;
    SteamAPI_SteamNetworkingIdentity_SetSteamID64(*identity, steamID);

    return send_message(*identity, message, reliable);
}

send_message :: (recipient: *SteamNetworkingIdentity, message: string, reliable: bool = true) -> bool
{
    flags: s32;
    if reliable
        flags |= k_nSteamNetworkingSend_Reliable;
    result := SteamAPI_ISteamNetworkingMessages_SendMessageToUser(steamMessages, recipient, message.data, xx message.count, flags, TREMBLE_CHANNEL);

    return result == .k_EResultOK;
}

send_packet_to_steamid :: (packet: *Packet, steamID: u64, reliable: bool = true) -> bool
{
    identity: SteamNetworkingIdentity;
    SteamAPI_SteamNetworkingIdentity_SetSteamID64(*identity, steamID);

    return send_packet(packet, *identity, reliable);
}

send_packet_to_lobby :: (packet: *Packet, reliable: bool = true)
{
    if !g_CurrentLobby.isHost
    {
        log_network_error("Cannot send packet to lobby: not the host.");
        return;
    }

    for g_CurrentLobby.members
    {
        if it.steamID == g_LocalSteamID
            continue;

        // log("sending packet of type % to lobby member % (%)", packet.type, it.name, it.steamID);
        send_packet(packet, *it.identity, reliable);
    }
}

send_packet :: (packet: *Packet, recipient: *SteamNetworkingIdentity, reliable: bool = true) -> bool
{
    builder: String_Builder;
    serialise_packet(*builder, packet);
    payload := builder_to_string(*builder);
    
    return send_message(recipient, payload, reliable);
}

handle_message :: (message: *SteamNetworkingMessage_t) -> bool
{
    data := string.{data = message.m_pData, count = message.m_cbSize};
    if data.count < size_of(Packet_Type)
    {
        log_network_error("Received message that is too small to contain a packet type. Message size: % bytes.", message.m_cbSize);
        return false;
    }

    packetType := (cast(*Packet_Type) data.data).*;

    Err :: () #expand
    {
        log_network_error("Failed to deserialise packet of type %.", packetType);
        `return false;
    }

    #insert -> string
    {
        TEMPLATE :: #string END
        if packetType == 
        {
            %

            case;
                log_network_error("Received message with invalid packet type.");
                return false;
        }
        END

        builder: String_Builder;

        for Packet_Types
        {
            append(*builder, tprint("case .%; success, packet := deserialise_packet(*data, %); if !success Err(); handle_%(*packet);\n",
                it, it, to_lower_copy(tprint("%", it),, temp)));
        }

        return tprint(TEMPLATE, builder_to_string(*builder));
    }

    return true;    
}

packet_type_to_type :: (type: Packet_Type) -> Type
{
    if type < 1 || type > Packet_Types.count
    {
        log_network_error("Invalid packet type: %", type);
        return void;
    }
    return Packet_Types[type - 1];
}

deserialise_packet :: (data: *string, $PacketType: Type) -> success: bool, packet: PacketType
{
    packet: PacketType;

    structType := cast(*Type_Info_Struct) PacketType;
    if !deserialise_struct(data, *packet, structType)
        return false, .{};

    if PacketType != packet_type_to_type(packet.type)
    {
        log_network_error("Failed to deserialise packet: expected type % but got type %.", PacketType, packet_type_to_type(packet.type));
        return false, .{};
    }

    return true, packet;
}

deserialise_struct :: (data: *string, out: *void, structType: *Type_Info_Struct) -> success: bool
{
    for structType.members
    {
        // log("deserializing member % of type %", it.name, it.type.type);

        if it.type.type ==
        {
            case .BOOL;    #through;
            case .ENUM;    #through;
            case .INTEGER; #through;
            case .FLOAT;
                if data.count < it.type.runtime_size
                {
                    log_network_error("Failed to deserialise struct: data is too small to contain member % of type %. There's only % bytes available, but % bytes are needed.", 
                        it.name, it.type.type, data.count, it.type.runtime_size);
                    return false;
                }

                memcpy(cast(*void) (out + it.offset_in_bytes), data.data, it.type.runtime_size);
                Advance(data, it.type.runtime_size);

            case .STRING;
                if data.count < size_of(s64)
                {
                    log_network_error("Failed to deserialise struct: data is too small to contain length of string member %.", it.name);
                    return false;
                }

                str := read_length_prefixed_string_from_data_copy(data);
                (cast(*string) (out + it.offset_in_bytes)).* = str;

            case .ARRAY;
                arrayType := cast(*Type_Info_Array) it.type;
                memberType := arrayType.element_type;
                if memberType != xx u8
                {
                    log_network_error("Failed to deserialise struct: member % of type % is an array of unsupported type %. Only arrays of u8 are supported.", it.name, it.type.type, memberType);
                    return false;
                }

                if data.count < size_of(s64)
                {
                    log_network_error("Failed to deserialise struct: data is too small to contain length of array member %.", it.name);
                    return false;
                }

                arraySize := ReadFromStr(data, s64);
                if data.count < arraySize.*
                {
                    log_network_error("Failed to deserialise struct: data is too small to contain array member % of type %. There's only % bytes available, but % bytes are needed.", 
                        it.name, it.type.type, data.count, arraySize.*);
                    return false;
                }

                array: Resizable_Array;
                array.data = alloc(arraySize.*);
                memcpy(array.data, data.data, arraySize.*);
                (cast(*Resizable_Array) (out + it.offset_in_bytes)).* = array;

            case .STRUCT;
                memberStructType := cast(*Type_Info_Struct) it.type;

                // Some special cases.
                if memberStructType.name ==
                {
                    case "Asset_Ref";
                        assetType := find_param(memberStructType, "Asset_Type", Type);
                        assetRef := (cast(*Asset_Ref(Asset)) (out + it.offset_in_bytes));
                        assetRef.* = get_asset_of_runtime_type(assetType.*, (cast(*u64) data.data).*);
                        Advance(data, it.type.runtime_size);
                        continue;
                }

                success := deserialise_struct(data, (cast(*void) (out + it.offset_in_bytes)), memberStructType);
                if !success
                    return false;

            case;
                log_network_error("Failed to deserialise struct: member % of type % is not a supported type for packet serialisation.", it.name, it.type.type);
                return false;
        }
    }

    return true;
}

serialise_struct :: (builder: *String_Builder, data: *void, type: *Type_Info_Struct) -> bool
{
    for type.members
    {
        // log("serializing member % of type %", it.name, it.type.type);
        if it.type.type ==
        {
            // These types are ones that can be directly copied into the packet data.
            case .BOOL;    #through;
            case .ENUM;    #through;
            case .INTEGER; #through;
            case .FLOAT;
                append(builder, cast(*void) (data + it.offset_in_bytes), it.type.runtime_size);

            // String needs some special handling (length prefixing)
            case .STRING;
                write_length_prefixed_string_to_builder(builder, (cast(*string) (data + it.offset_in_bytes)).*);

            case .ARRAY;
                arrayType := cast(*Type_Info_Array) it.type;
                memberType := arrayType.element_type;
                if memberType != xx u8
                {
                    log_network_error("Failed to serialise struct: member % of type % is an array of unsupported type %. Only arrays of u8 are supported.", it.name, it.type.type, memberType);
                    return false;
                }

                array := (cast(*Resizable_Array) (data + it.offset_in_bytes)).*;
                write_length_prefixed_string_to_builder(builder, string.{data = array.data, count = array.count * memberType.runtime_size});

            case .STRUCT;
                memberStructType := cast(*Type_Info_Struct) it.type;

                // Some special cases.
                if memberStructType.name ==
                {
                    case "Asset_Ref";
                        // mware(@todo @robustness): We assume Asset_Refs are u64 ids, not pointers.
                        // We should probably make Asset_Ref a tagged union, so we can tell what it is, 
                        // and resolve the pointer back to an asset id if it is a pointer.
                        append(builder, cast(*void) (data + it.offset_in_bytes), it.type.runtime_size);
                        continue;
                }

                if !serialise_struct(builder, (cast(*void) (data + it.offset_in_bytes)), memberStructType)
                    return false;

            case;
                log_network_error("Failed to serialise struct: member % of type % is not a supported type for packet serialisation.", it.name, it.type.type);
                return false;
        }
    }

    return true;
}

serialise_packet :: (builder: *String_Builder, packet: *Packet) -> bool
{
    type := packet_type_to_type(packet.type);
    if type == void
    {
        log_network_error("Failed to serialise packet: invalid packet type %", packet.type);
        return false;
    }

    typeInfo := cast(*Type_Info) type;
    if typeInfo.type != .STRUCT
    {
        log_network_error("Failed to serialise packet: type % is not a struct", type);
        return false;
    }

    structType := cast(*Type_Info_Struct) typeInfo;
    return serialise_struct(builder, packet, structType);
}

create_packet :: ($PacketType: Type) -> packet: PacketType
{
    packet: PacketType;
    for Packet_Types
    {
        if it == PacketType
        {
            packet.type = xx (it_index + 1);
            return packet;
        }
    }

    log_network_error("Failed to create packet: type % is not a valid packet type.", PacketType);
    return packet;
}

TREMBLE_CHANNEL: s32 : 1337;

#scope_file

#import "Basic";
