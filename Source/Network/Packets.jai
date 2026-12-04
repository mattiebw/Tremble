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
}

Map_Change_Packet :: struct @Packet
{
    using #as base: Packet;

    newMap: Asset_Ref(MapAsset);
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
        log("deserializing member % of type %", it.name, it.type.type);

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
        log("serializing member % of type %", it.name, it.type.type);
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

#scope_file

#import "Basic";
