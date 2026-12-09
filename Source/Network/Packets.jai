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
    if g_CurrentLobby.isHost
    {
        // If we've received a handshake packet from a client, they've finished connecting (loading the map, receiving initial entity data.)
        // Therefore, we can proceed to spawn their player entity in the world.
        member := lobby_get_member_by_steamid(*g_CurrentLobby, packet.sourceId);
        player := spawn_player(*g_Game.world, member);
        member.playerEntity = player.id;
        log_network("Spawned player entity % for lobby member % (%).", player.id, member.name, member.steamID);
        
        possessPacket := create_packet(Player_Possess_Packet);
        possessPacket.yourPlayer = player.id;
        send_packet_to_steamid(*possessPacket, member.steamID);
    }
    else
    {
        // Send them a handshake packet back, so that they know we're ready to receive player possession.
        response := create_packet(Handshake_Packet);
        response.sourceId = g_LocalSteamID;
        send_packet_to_steamid(*response, packet.sourceId);
    }
}

free_handshake_packet :: (packet: *Handshake_Packet)
{
    // Nothing to free for this packet type.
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

free_map_change_packet :: (packet: *Map_Change_Packet)
{
    // Nothing to free for this packet type.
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

free_lobby_disband_packet :: (packet: *Lobby_Disband_Packet)
{
    // Nothing to free for this packet type.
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

    g_dataSentThisSecond += xx message.count;

    return result == .k_EResultOK;
}

send_packet_to_steamid :: (packet: *Packet, steamID: u64, reliable: bool = true) -> bool
{
    identity: SteamNetworkingIdentity;
    SteamAPI_SteamNetworkingIdentity_SetSteamID64(*identity, steamID);

    return send_packet(packet, *identity, reliable);
}

send_packet_to_host :: (packet: *Packet, reliable: bool = true) -> bool
{
    if g_CurrentLobby.isHost
    {
        log_network_error("Cannot send packet to host: we are the host.");
        return false;
    }

    return send_packet_to_steamid(packet, g_CurrentLobby.host.steamID, reliable);
}

send_packet_to_lobby :: (packet: *Packet, except: u64 = 0, reliable: bool = true)
{
    if !g_CurrentLobby.isHost
    {
        log_network_error("Cannot send packet to lobby: not the host.");
        return;
    }

    for g_CurrentLobby.members
    {
        if it.steamID == except || it.steamID == g_LocalSteamID
            continue;

        // log("sending packet of type % to lobby member % (%)", packet.type, it.name, it.steamID);
        send_packet(packet, *it.identity, reliable);
    }
}

send_packet :: (packet: *Packet, recipient: *SteamNetworkingIdentity, reliable: bool = true) -> bool
{
    builder: String_Builder;
    success := serialise_packet(*builder, packet);
    if !success
    {
        log_network_error("Failed to serialise packet of type % for sending.", packet.type);
        reset(*builder);
        return false;
    }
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
            append(*builder, tprint("case .%; success, packet := deserialise_packet(*data, %); if !success Err(); handle_%(*packet); free_packet(*packet);\n",
                it, it, to_lower_copy(tprint("%", it),, temp)));
        }

        return tprint(TEMPLATE, builder_to_string(*builder));
    }

    return true;    
}

free_packet :: (packet: *Packet)
{
    #insert #run -> string
    {
        TEMPLATE :: #string END
        if packet.type == 
        {
            %

            case;
                log_network_error("Trying to free packet with invalid type.");
        }
        END

        builder: String_Builder;
        for Packet_Types
        {
            append(*builder, tprint("case .%; free_%(xx packet);\n", it, to_lower_copy(tprint("%", it),, temp)));
        }
        return tprint(TEMPLATE, builder_to_string(*builder));
    };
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
    if !deserialise_type(*packet, structType, data)
        return false, .{};

    if PacketType != packet_type_to_type(packet.type)
    {
        log_network_error("Failed to deserialise packet: expected type % but got type %.", PacketType, packet_type_to_type(packet.type));
        return false, .{};
    }

    return true, packet;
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
    return serialise_type(builder, structType, packet);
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
