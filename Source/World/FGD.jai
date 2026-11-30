FGD :: struct
{
    entities: [..]FGD_Entity;
}

FGD_Entity :: struct
{
    name:             string;
    help:             string;
    baseClass:        string;
    hasSize:          bool;
    minSize, maxSize: Vector3;
    hasModelKey:      bool;
    modelKey:         string;
    props:            [..]FGD_Property;
    initialised:      *void; // The initialised struct, used to get default values for properties.
}

FGD_Property :: struct
{
    name:        string;
    displayName: string;
    type:        string;
    default:     string;
    help:        string;
}

fgd_export :: (path: string)
{
    log_core("Exporting FGD to '%'", path);

    fgd: FGD;
    defer fgd_free(*fgd);

    for Entity_Types
    {
        if it_index == 0 continue; // The first entry is void (invalid!)
        fgd_add_entity(*fgd, it);
    }

    fgd_write(*fgd, path);
}

get_help :: (notes: []string) -> string
{
    for notes
    {
        if starts_with(it, "?")
            return slice(it, 1, it.count - 1);
    }

    return "";
}

get_property_note :: (notes: []string, propertyName: string) -> found: bool, value: string
{
    for notes
    {
        if starts_with(it, propertyName)
        {
            afterName := slice(it, propertyName.count, it.count - propertyName.count);
            if starts_with(afterName, ":")
                return true, slice(afterName, 1, afterName.count - 1);
        }
    }

    return false, "";
}

get_vec3_property_note :: (notes: []string, propertyName: string) -> found: bool, value: Vector3
{
    found, prop := get_property_note(notes, propertyName);
    if !found
        return false, .{0, 0, 0};

    parts := split(prop, ",",, temp);
    if parts.count != 3
        return false, .{0, 0, 0};

    return true, .{string_to_float(parts[0]), string_to_float(parts[1]), string_to_float(parts[2])};
}

get_size_property_note :: (notes: []string, propertyName: string) -> found: bool, min: Vector3, max: Vector3
{
    found, prop := get_property_note(notes, propertyName);
    if !found
        return false, .{0, 0, 0}, .{0, 0, 0};

    parts := split(prop, ",",, temp);
    if parts.count != 3 && parts.count != 6
        return false, .{0, 0, 0}, .{0, 0, 0};

    if parts.count == 3
    {
        size := Vector3.{string_to_float(parts[0]), string_to_float(parts[1]), string_to_float(parts[2])};
        return true, -size / 2, size / 2;
    }
    else
    {
        min := Vector3.{string_to_float(parts[0]), string_to_float(parts[1]), string_to_float(parts[2])};
        max := Vector3.{string_to_float(parts[3]), string_to_float(parts[4]), string_to_float(parts[5])};
        return true, min, max;
    }
}

fgd_get_type_string :: (member: *Type_Info_Struct_Member) -> string
{
    typeInfo := member.type;

    if typeInfo.type ==
    {
        case .BOOL;    #through; // For now, bools are integers. (0 = false, not 0 = true)
        case .INTEGER; return "integer";
        case .FLOAT;   return "float";

        case .VARIANT;
        {
            variantInfo := cast(*Type_Info_Variant) typeInfo;
            if variantInfo.name ==
            {
                case "Entity_ID";
                    return "string"; // Entity_IDs are stored as targetname strings in the FGD, and converted to IDs at load time.
                                     // mware(@todo): This isn't true yet!
            }
        }

        case .STRING;  return "string";
    }

    return "string";
}

fgd_get_default_string :: (member: *Type_Info_Struct_Member, initialised: *void) -> string
{
    typeInfo := member.type;

    if typeInfo.type ==
    {
        case .BOOL;
            value := cast(*bool) (cast(*u8) initialised + member.offset_in_bytes);
            return ifx value.* then "1" else "0";
        
        case .INTEGER;
            intInfo := cast(*Type_Info_Integer) typeInfo;

            Do :: (signed: Type, unsigned: Type) #expand
            {
                if `intInfo.signed
                    `return tprint("%", (cast(*unsigned) (cast(*u8) `initialised + `member.offset_in_bytes)).*);
                else
                    `return tprint("%", (cast(*signed) (cast(*u8) `initialised + `member.offset_in_bytes)).*);
            }

            if intInfo.runtime_size ==
            {
                case 1; Do(u8, s8);
                case 2; Do(u16, s16);
                case 4; Do(u32, s32);
                case 8; Do(u64, s64);
            }

        case .FLOAT;
            floatInfo := cast(*Type_Info_Float) typeInfo;
            if floatInfo.runtime_size ==
            {
                case 4; return tprint("%", (cast(*float32) (cast(*u8) initialised + member.offset_in_bytes)).*);
                case 8; return tprint("%", (cast(*float64) (cast(*u8) initialised + member.offset_in_bytes)).*);
            }

        case .STRING;
            return tprint("%", (cast(*string) (cast(*u8) initialised + member.offset_in_bytes)).*);
    }

    return "\"\"";
}

fgd_add_entity :: (fgd: *FGD, entityType: Type) -> bool
{
    typeInfo := cast(*Type_Info) entityType;
    if (typeInfo.type != .STRUCT)
    {
        log_core_error("fgd_add_entity called with non struct type! (it was a %)", typeInfo.type);
        return false;
    }

    structInfo := cast(*Type_Info_Struct) typeInfo;
    if array_find(structInfo.notes, "FGDIgnore")
    {
        log_core("Skipping entity type '%' because it has the 'FGDIgnore' note", structInfo.name);
        return false;
    }

    log_core("Adding entity type '%' to FGD", structInfo.name);

    if !array_find(structInfo.notes, "Entity")
    {
        log_core_error("Entity type '%' does not have the 'Entity' note, so it will not be added to the FGD", structInfo.name);
        return false;
    }

    ent := array_add(*fgd.entities);
    ent.name = structInfo.name;
    ent.help = get_help(structInfo.notes);
    ent.baseClass = "PointClass"; // @todo: Do we have brush types?

    foundSize, min, max := get_size_property_note(structInfo.notes, "Size");
    ent.hasSize = foundSize;
    ent.minSize = min;
    ent.maxSize = max;

    ent.initialised = alloc(structInfo.runtime_size);
    if structInfo.initializer
        structInfo.initializer(ent.initialised);
    else
        memset(ent.initialised, 0, structInfo.runtime_size);

    add_struct_members :: (ent: *FGD_Entity, structInfo: *Type_Info_Struct)
    {
        for *structInfo.members
        {
            if it.flags & .AS
            {
                subStructInfo := cast(*Type_Info_Struct) it.type;
                add_struct_members(ent, subStructInfo);
                continue;
            }

            if array_find(it.notes, "FGDIgnore")
                continue;

            if array_find(it.notes, "FGDModel")
            {
                ent.hasModelKey = true;
                ent.modelKey = it.name;
            }

            prop := array_add(*ent.props);
            prop.name = it.name;
            prop.displayName = humanise_camel_case(it.name,, temp);
            prop.type = fgd_get_type_string(it);
            prop.default = fgd_get_default_string(it, ent.initialised);
            prop.help = get_help(it.notes);
        }
    }

    add_struct_members(ent, structInfo);

    return true;
}

fgd_write :: (fgd: *FGD, path: string) -> bool
{
    builder: String_Builder;

    append(*builder, "// Tremble FGD file. Generated by passing -genFgd to the game.\n\n");

    for fgd.entities
    {
        // Ugly formatting here; sorry!
        MAIN_TEMPLATE :: #string END
@(Base)(Size)(Model) = (Name) : "(Help)"
[
(Props)
]

        END

        PROP_TEMPLATE :: #string END
    (Name)((Type)) : "(DisplayName)" : (Default) : "(Help)"
        END

        props: String_Builder;
        defer reset(*props);
        for it.props
        {
            prop := replace(PROP_TEMPLATE, "(Name)", it.name,, temp);
            prop = replace(prop, "(Type)", it.type,, temp);
            prop = replace(prop, "(DisplayName)", it.displayName,, temp);
            prop = replace(prop, "(Default)", it.default,, temp);
            prop = replace(prop, "(Help)", it.help,, temp);
            append(*props, prop);
        }

        size := "";
        if it.hasSize // Z-up, so swizzle Y and Z
            size = tprint(" size(% % %, % % %)", it.minSize.x, it.minSize.z, it.minSize.y, it.maxSize.x, it.maxSize.z, it.maxSize.y);

        model := "";
        if it.hasModelKey
            model = tprint(" model({ \"path\": %, \"scale\": % })", it.modelKey, TREMBLE_TO_MAP_SCALE);

        out := replace(MAIN_TEMPLATE, "(Base)", it.baseClass,, temp);
        out = replace(out, "(Name)", it.name,, temp);
        out = replace(out, "(Help)", it.help,, temp);
        out = replace(out, "(Props)", trim_right(builder_to_string(*props,, temp), "\n\r"),, temp);
        out = replace(out, "(Size)", size,, temp);
        out = replace(out, "(Model)", model,, temp);

        append(*builder, out);
    }

    write_entire_file(path, builder_to_string(*builder,, temp));

    return true;
}

fgd_free :: (fgd: *FGD)
{
    for fgd.entities
    {
        array_free(it.props);
    }

    array_free(fgd.entities);
}

WORLD_TEXTURE_BASEDIR :: "Textures/World";

#scope_file

#import "Basic";
#import "Utility";
#import "String";
