ReadFromStr :: (data: *string, $TypeToRead: Type) -> *TypeToRead #expand
{
    if data.count < size_of(TypeToRead)
        return null;

    out := (cast(*TypeToRead)data.data);

    data.data += size_of(TypeToRead);
    data.count -= size_of(TypeToRead);

    return out;
}

write_length_prefixed_string_to_file :: inline (file: *File, str: string) -> success: bool
{
    success := file_write(file, *str.count, size_of(s64));
    success &= file_write(file, str.data, str.count);
    return success;
}

read_length_prefixed_string_from_file :: inline (file: *File) -> str: string, success: bool
{
    size: s64;
    success := file_read(file, *size, size_of(s64));
    if !success
        return .{}, false;

    str := alloc_string(size);

    success &= file_read(file, str.data, size);

    return str, success;
}

write_length_prefixed_string_to_builder :: inline (builder: *String_Builder, str: string)
{
    append(builder, xx *str.count, size_of(s64));
    append(builder, str.data, str.count);
}

read_length_prefixed_string_from_data_copy :: inline (data: *string) -> str: string
{
    size := ReadFromStr(data, s64);
    
    str := alloc_string(size.*);
    if data.count < size.*
    {
        log("Failed to read length-prefixed string: data is too small to contain the string. There's only % bytes available, but % bytes are needed.", data.count, size.*);
        return .{};
    }
    memcpy(str.data, data.data, size.*);

    Advance(data, size.*);

    return str;
}

append_raw :: inline (builder: *String_Builder, data: $T) 
{
    append(builder, cast(*u8) *data, size_of(T));
}

append_pointer :: inline (builder: *String_Builder, data: *void) 
{
    append(builder, cast(*u8) *data, size_of(*void));
}

// Calculate the offset of a given member.
// Note that if you #run this, you'll get the offset on the architecture you're compiling WITH, not FOR.
offset_of :: ($T: Type, $member: string) -> int 
{
    for type_info(T).members {
        if it.name == member return it.offset_in_bytes;
    }

    assert(false, "Type '%' does not have member '%'", T, member);
    return -1;
}

array_find_any :: (array: [] $T, array2: [] T, $compare: (T, T) -> bool = null) -> bool, s64 {
    for array2 {
        found, index := array_find(array, it, compare);
        if found return true, index;
    }
    
    return false, -1;  // Not found.
}

// Returns an array of all files under root of the given extension (don't include the dot), 
// excluding files under exclude (which are checked via the file's full_name). 
// The output array is dynamically allocated, and the caller is responsible for freeing it.
find_all_files :: (root: string, extension: string, exclude: []string) -> [..]string
{
    Data :: struct
    {
        exclude: []string;
        extension: string;
        output: [..]string;
    }

    trimmedRoot := trim(root, "/\\");
    data := Data.{exclude=exclude, extension=extension};

    visit_files(trimmedRoot, true, *data, (info: *File_Visit_Info, data: *Data) {
        ext, found := path_extension(info.full_name);
        if found && ext == data.extension && !array_find(data.exclude, info.full_name)
        {
            array_add(*data.output, info.full_name);
        }
    });

    return data.output;
}

pascal_case_to_snake_case :: (input: string) -> output: string
{
    outputBuilder: String_Builder;
    outputBuilder.allocator = temp;

    for input {
        if it >= #char "A" && it <= #char "Z"
        {
            if it_index != 0
                append(*outputBuilder, #char "_");
            append(*outputBuilder, to_lower(it));
        }
        else
            append(*outputBuilder, it);
    }

    return builder_to_string(*outputBuilder);
}

// helloThisIsATestLOL = Hello This Is A Test LOL
// #run log("humanise_camel_case('helloThisIsATestLOL') = '%'", humanise_camel_case("helloThisIsATestLOL"));

humanise_camel_case :: (input: string) -> output: string
{
    outputBuilder: String_Builder;
    outputBuilder.allocator = temp;

    justAddedSpace := false;
    for input 
    {
        if it_index == 0
        {
            append(*outputBuilder, to_upper(it));
            continue;
        }

        if it >= #char "A" && it <= #char "Z"
        {
            if !justAddedSpace || (it_index + 1 < input.count && input[it_index + 1] >= #char "a" && input[it_index + 1] <= #char "z")
                append(*outputBuilder, #char " ");
            append(*outputBuilder, to_upper(it));
            justAddedSpace = true;
        }
        else
        {
            append(*outputBuilder, it);
            justAddedSpace = false;
        }
    }

    return builder_to_string(*outputBuilder);
}

// #run
// {
//     test: [..]s32;
//     array_add(*test, 1);
//     array_add(*test, 2);
//     array_add(*test, 3);
//     log("test = %", test);
//     reverse_array(*test);
//     log("test reverse = %", test);
// }

reverse_array :: (array: *[..]$T)
{
    for i: 0..(array.count / 2) - 1
        swap(*array.*[i], *array.*[array.count - 1 - i]);
}

DegToRad :: (degrees: float) -> float #expand
{
    return degrees * (3.14159 / 180.0);
}

RadToDeg :: (radians: float) -> float #expand
{
    return radians * (180.0 / 3.14159);
}

DegToRad :: (vec: Vector3) -> Vector3 #expand
{
    return .{DegToRad(vec.x), DegToRad(vec.y), DegToRad(vec.z)};
}

RadToDeg :: (vec: Vector3) -> Vector3 #expand
{
    return .{RadToDeg(vec.x), RadToDeg(vec.y), RadToDeg(vec.z)};
}

Advance :: (str: *string, by := 1) #expand
{
    str.data += by;
    str.count -= by;
}

EatOneNewLine :: (str: *string) #expand
{
    if str.count > 0 && str.data.* == #char "\r"
        Advance(str);
    if str.count > 0 && str.data.* == #char "\n"
        Advance(str);
}

EatWhitespace :: (str: *string) #expand
{
    while str.count > 0 && (str.data.* == #char " " || str.data.* == #char "\t")
    {
        Advance(str);
    }
}

EatWhitespaceAndNewLines :: (str: *string) #expand
{
    while str.count > 0 && (str.data.* == #char " " || str.data.* == #char "\t" || str.data.* == #char "\r" || str.data.* == #char "\n")
    {
        Advance(str);
    }
}

EatTabsAndSpaces :: (in: *string) #expand
{
    while in.count > 0 && (in.data[0] == #char " " || in.data[0] == #char "\t")
    {
        Advance(in);
    }
}

EatUntilNewLine :: (in: *string) #expand
{
    while in.count > 0 && in.data[0] != #char "\n"
    {
        Advance(in);
    }
}

get_string_until :: (str: *string, $Delim: u8, $DelimEscaper: u8 = #char "\\", $ShouldAdvance: bool) -> string
{
    count := 0;
    while count < str.count && !(str.data[count] == Delim && (count == 0 || str.data[count - 1] != DelimEscaper))
        count += 1;
    
    #if ShouldAdvance
    {
        strSlice := slice(str.*, 0, count);
        Advance(str, count);
        return strSlice;
    } 
    else
        return slice(str.*, 0, count);
}

get_string_until_whitespace :: (str: *string, $ShouldAdvance: bool) -> string
{
    count := 0;
    while count < str.count && str.data[count] != #char " " && str.data[count] != #char "\t"
        count += 1;
    
    #if ShouldAdvance
    {
        strSlice := slice(str.*, 0, count);
        Advance(str, count);
        return strSlice;
    } 
    else
        return slice(str.*, 0, count);
}

get_string_until_newline :: (str: *string, $ShouldAdvance: bool) -> string
{
    count := 0;
    while count < str.count && str.data[count] != #char "\r" && str.data[count] != #char "\n"
        count += 1;
    
    #if ShouldAdvance
    {
        strSlice := slice(str.*, 0, count);
        Advance(str, count);
        return strSlice;
    } 
    else
        return slice(str.*, 0, count);
}

xyz :: (vec: Vector4) -> Vector3 #expand
{
    return .{vec.x, vec.y, vec.z};
}

find_param :: (ti: *Type_Info_Struct, name: string, $T: Type) -> *T {
    for param: ti.specified_parameters {
        if param.name == name {
            // check the declared type matches what you're asking for
            assert(param.type == type_info(T));

            value := (cast(*T) *ti.constant_storage[param.offset_into_constant_storage]);
            return value;
        }
    }
    assert(false, "Failed to find parameter");
    return null;
}

type_is_valid_for_direct_replication :: (type: *Type_Info) -> bool
{
    if type.type ==
    {
        case .BOOL;    #through;
        case .ENUM;    #through;
        case .INTEGER; #through;
        case .FLOAT;   return true;

        case .VARIANT;
            variantInfo: *Type_Info_Variant = xx type;
            return type_is_valid_for_direct_replication(variantInfo.variant_of);
        
        case .STRUCT;
            structInfo: *Type_Info_Struct = xx type;

            // mware(@hack @todo): Asset_Ref is technically POD, but we serialise it differently, so we don't 
            // allow it to be directly replicated.
            // We should have a better way for defining custom serialisation for types, at which point, we could
            // check if a custom serialisation function exists for this type, and if so, return false.
            if structInfo.name == "Asset_Ref"
                return false;

            for structInfo.members
            {
                if it.flags & .CONSTANT continue;
                if !type_is_valid_for_direct_replication(it.type)
                    return false;
            }
            return true;

        case .ARRAY;
            arrayInfo: *Type_Info_Array = xx type;
            if arrayInfo.array_type != .FIXED
                return false;
            return type_is_valid_for_direct_replication(arrayInfo.element_type);
    }

    return false;
}

random_element_in_bucket_array :: (array: *$T/Bucket_Array) -> *T.type, bool 
{
    if array.count == 0 
        return null, false;

    target := cast(s64) (random_get() % (cast(u64) array.count));

    i := 0;
    for *array {
        if i == target  return it, true;
        i += 1;
    }

    return null, false;
}

#scope_file

#import "Basic";
#import "Bucket_Array";
#import "File_Utilities";
#import "File";
#import "Math";
#import "String";
#import "Random";
