#placeholder Entity_Types;

Entity_Kind :: enum u32
{
    Invalid :: 0;

    #insert -> string
    {
        builder: String_Builder;
        for 1..Entity_Types.count-1 // Skip the first one, which is void.
            append(*builder, tprint("    % :: %;", Entity_Types[it], get_hash(tprint("%", Entity_Types[it]))));

        str := builder_to_string(*builder);
        #if CODEGEN_DEBUG log("Generated Entity_Kind enum: %", str);
        return str;
    }
}

Entity_ID :: #type,distinct u64;

Update_Function :: #type (e: *Entity, dt: float64); 
Render_Function :: #type (e: *Entity, renderer: *Renderer);

Entity :: struct @Entity
{
    id:        Entity_ID;
    kind:      Entity_Kind;
    world:     *World;
    transform: Transform;

    update:    Update_Function;
    render:    Render_Function;
}

Player :: struct @Entity
{
    using #as entity: Entity;
    health: float64 = 100;

    update = (e: *Entity, dt: float64)
    {
        using player := cast(*Player) e;
        health -= 10 * dt;
    };
}

Transform :: struct
{
    position: Vector3;
    rotation: Vector3;
    scale:    Vector3;
}

get_entity_type :: (e: *Entity) -> Type
{
    #insert #run -> string
    {
        builder: String_Builder;
        append(*builder, "if e.kind == { ");
        for 1..Entity_Types.count-1
            append(*builder, tprint("case %; return type_of(%); ", get_hash(tprint("%", Entity_Types[it])), Entity_Types[it]));
        append(*builder, "case; return type_of(void); }");

        str := builder_to_string(*builder);
        #if CODEGEN_DEBUG log("Generated get_entity_type: %", str);
        return str;
    };
}

entity_kind_of :: ($T: Type) -> Entity_Kind
{
    return cast(Entity_Kind) #run get_hash(tprint("%", T));
}

generate_entity_id :: () -> Entity_ID
{
    return xx random_get();
}

new_entity :: ($Kind: Type) -> *Kind
{
    e := New(Kind);
    e.kind = entity_kind_of(Kind);
    e.id = generate_entity_id();
    return e;
}

new_entity_by_kind :: (kind: Entity_Kind) -> *Entity
{
    #insert #run -> string
    {
        builder: String_Builder;
        append(*builder, "if kind == { ");
        for 1..Entity_Types.count-1
            append(*builder, tprint("case %; return new_entity(%); ", get_hash(tprint("%", Entity_Types[it])), Entity_Types[it]));
        append(*builder, "case; return null; }");

        str := builder_to_string(*builder);
        #if CODEGEN_DEBUG log("Generated new_entity_by_kind: %", str);
        return str;
    };
}

destroy_entity :: (e: *Entity)
{
    free(e);
}

duplicate_entity :: (e: *Entity) -> *Entity
{
    size := (cast(*Type_Info) get_entity_type(e)).runtime_size;
    data := alloc(size);
    memcpy(data, e, size);
    newEntity := cast(*Entity) data;
    newEntity.id = generate_entity_id();
    return newEntity;
}

#scope_file

#import "Basic";
#import "Hash";
#import "Random";
