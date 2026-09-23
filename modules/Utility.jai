ReadFromStr :: (data: *string, $TypeToRead: Type) -> *TypeToRead #expand
{
    out := (cast(*TypeToRead)data.data);

    data.data += size_of(TypeToRead);
    data.count -= size_of(TypeToRead);

    return out;
}

append_raw :: inline (builder: *String_Builder, data: $T) 
{
    append(builder, cast(*u8) *data, size_of(T));
}

append_pointer :: inline (builder: *String_Builder, data: *void) 
{
    append(builder, cast(*u8) *data, size_of(*void));
}

#import "Basic";
