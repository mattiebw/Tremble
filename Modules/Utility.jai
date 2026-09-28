ReadFromStr :: (data: *string, $TypeToRead: Type) -> *TypeToRead #expand
{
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

append_raw :: inline (builder: *String_Builder, data: $T) 
{
    append(builder, cast(*u8) *data, size_of(T));
}

append_pointer :: inline (builder: *String_Builder, data: *void) 
{
    append(builder, cast(*u8) *data, size_of(*void));
}

#scope_file

#import "File";
#import "Basic";
