#placeholder Entity_Types;

Entity_Kind :: enum u32
{
    Invalid :: 0;

    #insert -> string
    {
        builder: String_Builder;
        for 1..Entity_Types.count-1 // Skip the first one, which is void.
            append(*builder, tprint("   % :: %;\n", Entity_Types[it], entity_name_hash(tprint("%", Entity_Types[it]))));

        str := builder_to_string(*builder);
        #if CODEGEN_DEBUG log("Generated Entity_Kind enum: %", str);
        return str;
    }
}

Entity_ID :: #type,distinct u64;

Entity_Bucket_Locator :: struct
{
    kind: Entity_Kind;
    locator: Bucket_Locator;
}

// mware(@todo): Make it possible to customise bucket size per entity type via a note.
// We'll have to update the initial code gen to parse that data from the note.
Entity_Container :: struct
{
    id_to_locator: Table(Entity_ID, Entity_Bucket_Locator);

    #insert #run -> string
    {
        builder: String_Builder;

        for 1..Entity_Types.count-1 // Skip the first one, which is void.
        {
            entityType := Entity_Types[it];
            append(*builder, tprint("    %_bucket: Bucket_Array(%, 16);\n", to_lower_copy(tprint("%", entityType)), entityType));
        }

        str := builder_to_string(*builder);
        #if CODEGEN_DEBUG log("Generated Entity_Container buckets: %", str);
        return str;
    };
}

Update_Function :: #type (e: *Entity, dt: float64); 
Render_Function :: #type (e: *Entity, renderer: *Renderer);

Entity :: struct @Entity
{
    id:        Entity_ID;
    kind:      Entity_Kind;
    world:     *World;

    update:    Update_Function;
    render:    Render_Function;
}

PrimitiveEntity :: struct @Entity
{
    using #as entity: Entity;

    transform: Transform;
    tint: Vector4 = .{1, 1, 1, 1};
}

Player :: struct @Entity
{
    using #as primEntity: PrimitiveEntity;

    health: float64 = 100;

    update = (e: *Entity, dt: float64)
    {
        using player := cast(*Player) e;
        health -= 10 * dt;
        log_core("Player health: %", player.health);
    };
}

TEST_ENTS_TEMPLATE :: #string END
TestEntity% :: struct @Entity
{
    using #as entity: Entity;
}
END

#insert #run -> string
{
    builder: String_Builder;
    for 1..100
        append(*builder, tprint(TEST_ENTS_TEMPLATE, it));

    return builder_to_string(*builder);
};

entity_name_hash :: (name: string) -> u32
{
    return native_XXH32(name.data, xx name.count, 0);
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
        append(*builder, "if e.kind == {\n");
        for 1..Entity_Types.count-1
            append(*builder, tprint("case %;\n  return type_of(%);\n", entity_name_hash(tprint("%", Entity_Types[it])), Entity_Types[it]));
        append(*builder, "case;\n  return type_of(void);\n}");

        str := builder_to_string(*builder);
        #if CODEGEN_DEBUG log("Generated get_entity_type: %", str);
        return str;
    };
}

entity_kind_of :: ($T: Type) -> Entity_Kind
{
    return cast(Entity_Kind) #run entity_name_hash(tprint("%", T));
}

generate_entity_id :: () -> Entity_ID
{
    return xx random_get();
}

init_entity :: ($Kind: Type, e: *Kind)
{
    e.id = generate_entity_id();
    e.kind = entity_kind_of(Kind);
}

gen_new_entity_function :: (callback: #type (e: Type) -> string) -> string
{
    TEMPLATE :: #string END
        case %;
            e, locator := find_and_occupy_empty_slot(*container.%_bucket);
            init_entity(%, e);
            table_add(*container.id_to_locator, e.id, .{kind = e.kind, locator = locator});
            return xx e;
    END

    builder: String_Builder;
    append(*builder, "if kind == {\n");
    for 1..Entity_Types.count-1
        append(*builder, tprint(TEMPLATE, callback(Entity_Types[it]), to_lower_copy(tprint("%", Entity_Types[it])), Entity_Types[it]));
    append(*builder, "case;\n  return null;\n}");

    str := builder_to_string(*builder);
    #if CODEGEN_DEBUG log("Generated new_entity_in_container_by_kind: %", str);
    return str;
}

new_entity_in_container :: (container: *Entity_Container, $kind: Type) -> *kind
{
    #insert #run gen_new_entity_function((e: Type) -> string { return tprint("%", e); });
}

new_entity_in_container_by_kind :: (container: *Entity_Container, kind: Entity_Kind) -> *Entity
{
    #insert #run gen_new_entity_function((e: Type) -> string { return tprint("%", entity_name_hash(tprint("%", e))); });
}

get_entity_from_container :: (container: *Entity_Container, id: Entity_ID) -> *Entity
{
    found, locator := table_find(*container.id_to_locator, id);
    if !found
        return null;
    
    #insert #run -> string
    {
        builder: String_Builder;
        append(*builder, "if locator.kind == {\n");
        for 1..Entity_Types.count-1
            append(*builder, tprint("case %;\n  return bucket_array_find_pointer(*container.%_bucket, locator.locator);\n", entity_name_hash(tprint("%", Entity_Types[it])), to_lower_copy(tprint("%", Entity_Types[it]))));
        append(*builder, "case; return null;\n}");

        str := builder_to_string(*builder);
        #if CODEGEN_DEBUG log("Generated get_entity_from_container: %", str);
        return str;
    };
}

entity_is_valid :: (e: *Entity) -> bool
{
    if !e
        return false;

    found, locator := table_find(*e.world.entities.id_to_locator, e.id);
    if !found
        return false;

    return true;
}

update_entities :: (container: *Entity_Container, dt: float64)
{
    #insert #run -> string
    {
        builder: String_Builder;
        for 1..Entity_Types.count-1
            append(*builder, tprint("for *container.%_bucket\n  if it.update\n    it.update(it, dt);\n", to_lower_copy(tprint("%", Entity_Types[it]))));

        str := builder_to_string(*builder);
        #if CODEGEN_DEBUG log("Generated update_entities: %", str);
        return str;
    };
}

render_entities :: (container: *Entity_Container, renderer: *Renderer)
{
    #insert #run -> string
    {
        builder: String_Builder;
        for 1..Entity_Types.count-1
            append(*builder, tprint("for *container.%_bucket\n  if it.render\n    it.render(it, renderer);\n", to_lower_copy(tprint("%", Entity_Types[it]))));

        str := builder_to_string(*builder);
        #if CODEGEN_DEBUG log("Generated render_entities: %", str);
        return str;
    };
}

destroy_entity :: (container: *Entity_Container, e: Entity_ID)
{
    found, locator := table_find(*container.id_to_locator, e);
    if !found
        return;

    #insert #run -> string
    {
        builder: String_Builder;
        append(*builder, "if locator.kind == {\n");
        for 1..Entity_Types.count-1
            append(*builder, tprint("case %;\n  bucket_array_remove(*container.%_bucket, locator.locator);\n  table_remove(*container.id_to_locator, e);\n", entity_name_hash(tprint("%", Entity_Types[it])), to_lower_copy(tprint("%", Entity_Types[it]))));
        append(*builder, "case; return;\n}");

        str := builder_to_string(*builder);
        #if CODEGEN_DEBUG log("Generated destroy_entity: %", str);
        return str;
    };
}

destroy_entity_container :: (container: *Entity_Container)
{
    table_reset(*container.id_to_locator);

    #insert #run -> string
    {
        builder: String_Builder;
        for 1..Entity_Types.count-1
            append(*builder, tprint("bucket_array_reset(*container.%_bucket);\n", to_lower_copy(tprint("%", Entity_Types[it]))));

        str := builder_to_string(*builder);
        #if CODEGEN_DEBUG log("Generated destroy_entity_container: %", str);
        return str;
    };
}

#scope_file

#import "Basic";
#import "Bucket_Array";
#import "Hash_Table";
#import "Random";
#import "String";
#import "xxHash";
