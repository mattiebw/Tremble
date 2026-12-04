Replicated_Property :: struct
{
    name:   string;
    id:     u32;
    type:   Type;
    offset: s32;
    size:   s32;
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

HashProperty :: (entity: *Entity, prop: Replicated_Property) -> hash: u32
{
    return native_XXH32(cast(*u8)entity + prop.offset, xx prop.size, 0);
}

replicate_entity :: (entity: *Entity)
{
    if !entity.replicated
        return;
    
    replicatedProps := get_replicated_properties(entity);

    for replicatedProps
    {
        hash := HashProperty(entity, it);
        if entity.propHashes[it_index] != hash
        {
            log("we need to replicate %", it.name);
            entity.propHashes[it_index] = hash;
        }
    }
}

#scope_file
