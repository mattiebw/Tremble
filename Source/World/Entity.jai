#placeholder Entity_Types;

//
// Entities
//
// The entity system is a simple way to manage game objects in the world.
//

// The Entity_Kind enum has an entry per entity type.
// Each entries value is the hash of the entity type's name, which is generated at compile time.
// We use the Entity_Types array, which is filled in by the codegen step in the build script (see Tremble.jai).
Entity_Kind :: enum u32
{
    Invalid :: 0;

    // Example:
    // Entity :: 1615982090;
    // PrimitiveEntity :: 751169263;
    // Player :: 4174052507;

    #insert -> string
    {
        builder: String_Builder;
        for 1..Entity_Types.count-1 // Skip the first one, which is void.
            append(*builder, tprint("   % :: %;\n", Entity_Types[it], EntityNameHash(tprint("%", Entity_Types[it]))));

        str := builder_to_string(*builder);
        #if CODEGEN_DEBUG log("Generated Entity_Kind enum: %", str);
        return str;
    }
}

// An Entity_ID is a unique identifier for an entity. It is generated at runtime when the entity is created.
// It's used to reference entities in a way that is independent of their memory address, and between clients over the network.
Entity_ID :: #type,distinct u64;

// Entity_Bucket_Locator is used to locate an entity in the Entity_Container.
// We map Entity_IDs to Entity_Bucket_Locators, which contain the entity's kind (so we know which Bucket_Array to look in), 
// and the locator for that entity in the Bucket_Array.
Entity_Bucket_Locator :: struct
{
    kind: Entity_Kind;
    locator: Bucket_Locator;
}

// The Entity_Container has a bucket array for each entity type, and a hash table that maps Entity_IDs to Entity_Bucket_Locators.
// You should only be using an Entity_Container and its functions to create, update, render, and destroy entities. 
// Don't try to manage the bucket arrays or hash table directly.
//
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

// Functions that each entity has.
Create_Function      :: #type (e: *Entity);
Update_Function      :: #type (e: *Entity, dt: float64);
Phys_Update_Function :: #type (e: *Entity, physics: *Physics_State, dt: float64);
Render_Function      :: #type (e: *Entity, renderer: *Renderer);
Destroy_Function     :: #type (e: *Entity);

// The base entity type.
Entity :: struct @Entity @FGDIgnore
{
    id:         Entity_ID;        @FGDIgnore
    kind:       Entity_Kind;      @FGDIgnore
    world:      *World;           @FGDIgnore
    owner:      u64;              @Replicated @FGDIgnore // The SteamID of the player that owns this entity, if any. (0 if no owner.)
    replicated: bool = false;     @FGDIgnore
    fromMap:    bool = false;     @FGDIgnore // If true, the entity was created from loading a map, meaning we don't need to replicate its creation.
    lerpTracks: [..]Interp_Track; @FGDIgnore // The interpolation tracks for this entity's interpolated replicated properties.
    propHashes: [..]u32;          @FGDIgnore

    create:     Create_Function;      @FGDIgnore
    update:     Update_Function;      @FGDIgnore
    physUpdate: Phys_Update_Function; @FGDIgnore
    render:     Render_Function;      @FGDIgnore
    destroy:    Destroy_Function;     @FGDIgnore
}

// A primitive entity is an entity that has a physical presence in the world, so they have a transform and a visual tint.

// mware(@todo): Should Transform be declared here?
Transform :: struct
{
    position: Vector3;
    rotation: Vector3;
    scale:    Vector3 = .{1, 1, 1};
}

lerp_angle :: (a: float32, b: float32, t: float32) -> float32
{
    delta := b - a;
    delta -= 360.0 * floor((delta + 180.0) / 360.0); // wrap to -180, 180
    return a + delta * t;
}

lerp :: (a: Transform, b: Transform, t: float32) -> Transform
{
    // log("lerp between % and % with t = %", a.position, b.position, t);
    out: Transform;
    out.position   = lerp(a.position, b.position, t);
    out.scale      = lerp(a.scale, b.scale, t);
    out.rotation.x = lerp_angle(a.rotation.x, b.rotation.x, t);
    out.rotation.y = lerp_angle(a.rotation.y, b.rotation.y, t);
    out.rotation.z = lerp_angle(a.rotation.z, b.rotation.z, t);
    return out;
}

transform_forward :: (t: *Transform) -> Vector3
{
    m := rotation_matrix(Matrix4, euler_to_quaternion(t.rotation));
    return .{-m._13, -m._23, -m._33};
}

euler_forward :: (euler: Vector3) -> Vector3
{
    q := euler_to_quaternion(euler);
    return .{
        -2 * (q.x*q.z + q.w*q.y),
        -2 * (q.y*q.z - q.w*q.x),
        -(1 - 2 * (q.x*q.x + q.y*q.y))
    };
}

transform_right :: (t: *Transform) -> Vector3
{
    m := rotation_matrix(Matrix4, euler_to_quaternion(t.rotation));
    return .{m._11, m._21, m._31};
}

transform_up :: (t: *Transform) -> Vector3
{
    m := rotation_matrix(Matrix4, euler_to_quaternion(t.rotation));
    return .{m._12, m._22, m._32};
}

PrimitiveEntity :: struct @Entity @FGDIgnore
{
    using #as entity: Entity;

    transform: Transform; @FGDIgnore  // Ignored in FGD, as the transform is handled by the map processor.
                          @Replicated
                          @Interp
                          @OwnerAuth

    tint: Vector4 = .{1, 1, 1, 1}; @"?Tint of the entity, in RGBA format. (0-1)"

    physics: Physics_Body; @FGDIgnore

    replicated = true;
}

// (Testing adding a lot of entity types to test the codegen and make sure it doesn't break.)

TEST_ENTS_TEMPLATE :: #string END
TestEntity% :: struct @Entity
{
    using #as entity: Entity;
}
END

#insert #run -> string
{
    builder: String_Builder;
    // for 1..100
    //     append(*builder, tprint(TEST_ENTS_TEMPLATE, it));

    return builder_to_string(*builder);
};

// The function that is used to hash entity names to generate the Entity_Kind enum values.
// mware(@todo): Right now, we call this a lot in every codegen function. We should call it once when doing the initial entity type gathering.
EntityNameHash :: (name: string) -> u32 #expand
{
    return native_XXH32(name.data, xx name.count, 0);
}

// Get an entities Type_Info from its Entity_Kind.
get_entity_kind_type :: (kind: Entity_Kind) -> Type
{
    #insert #run -> string
    {
        builder: String_Builder;
        append(*builder, "if kind == {\n");
        for 1..Entity_Types.count-1
            append(*builder, tprint("case %;\n  return %;\n", EntityNameHash(tprint("%", Entity_Types[it])), Entity_Types[it]));
        append(*builder, "case;\n  return void;\n}");

        str := builder_to_string(*builder);
        #if CODEGEN_DEBUG log("Generated get_entity_type: %", str);
        return str;
    };
}

// And a shorthand for getting an entities Type_Info from an entity pointer.
get_entity_type :: (e: *Entity) -> Type
{
    return get_entity_kind_type(e.kind);
}

entity_kind_of :: ($T: Type) -> Entity_Kind
{
    return cast(Entity_Kind) #run EntityNameHash(tprint("%", T));
}

// Generate an Entity_ID; for now, just a fully random number.
// Probably no real need for checking for collisions; u64 max is 18446744073709551615!
generate_entity_id :: () -> Entity_ID
{
    return xx random_get();
}

// Initialise an existing entity pointer with a new ID and its kind.
init_entity :: ($Kind: Type, e: *Kind, id: Entity_ID = 0)
{
    e.id = ifx id == 0 then generate_entity_id() else xx id;
    e.kind = entity_kind_of(Kind);
    if e.create
        e.create(e);
    init_entity_for_replication(e);
}

free_entity :: (e: *Entity)
{
    if e.destroy
        e.destroy(e);
    array_free(e.propHashes);
    array_free(e.lerpTracks);
}

// The new entity functions will allocate and initialise a new entity of a given Type or Entity_Kind in the given Entity_Container, and return a pointer to it.
// They are generated at compile time.
// There is a large switch statement that checks the entity kind or type, and allocates with the correct Bucket_Array.

new_entity_in_container :: (container: *Entity_Container, $kind: Type, id: Entity_ID = 0) -> *kind
{
    #insert #run tprint("e, locator := find_and_occupy_empty_slot(*container.%_bucket);", to_lower_copy(tprint("%", kind)));
    init_entity(kind, e, id);
    table_add(*container.id_to_locator, e.id, .{kind = e.kind, locator = locator});
    return e;
}

new_entity_in_container_by_kind :: (container: *Entity_Container, kind: Entity_Kind, id: Entity_ID = 0) -> *Entity
{
    #insert #run -> string
    {
        builder: String_Builder;
        append(*builder, "if kind == {\n");

        for 1..Entity_Types.count-1 {
            name := tprint("%", Entity_Types[it]);
            print_to_builder(*builder, "case %; return xx new_entity_in_container(container, %, id);\n", EntityNameHash(name), name);
        }

        append(*builder, "case;\n  log_core(\"Failed to create entity, invalid type.\");\n  return null;\n}");

        str := builder_to_string(*builder);
        #if CODEGEN_DEBUG log("Generated new_entity_in_container_by_kind: %", str);
        return str;
    };
}

// The get_entity_from_container function will return a pointer to an entity in the given Entity_Container by its Entity_ID, or null if it doesn't exist.
// It is generated at compile time, and has a large switch statement that checks the entity kind, and looks in the correct Bucket_Array.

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
            append(*builder, tprint("case %;\n  return bucket_array_find_pointer(*container.%_bucket, locator.locator);\n", EntityNameHash(tprint("%", Entity_Types[it])), to_lower_copy(tprint("%", Entity_Types[it]))));
        append(*builder, "case; return null;\n}");

        str := builder_to_string(*builder);
        #if CODEGEN_DEBUG log("Generated get_entity_from_container: %", str);
        return str;
    };
}

get_random_entity_from_container :: (container: *Entity_Container, $kind: Type) -> *kind
{
    #insert #run -> string
    {
        return tprint("return random_element_in_bucket_array(*container.%_bucket);", to_lower_copy(tprint("%", kind)));
    };
}

get_random_entity_from_container_by_kind :: (container: *Entity_Container, kind: Entity_Kind) -> *Entity
{
    #insert #run -> string
    {
        builder: String_Builder;
        append(*builder, "if kind == {\n");
        for 1..Entity_Types.count-1
            append(*builder, tprint("case %;\n  return random_element_in_bucket_array(*container.%_bucket);\n", EntityNameHash(tprint("%", Entity_Types[it])), to_lower_copy(tprint("%", Entity_Types[it]))));
        append(*builder, "case; return null;\n}");
        
        str := builder_to_string(*builder);
        #if CODEGEN_DEBUG log("Generated get_random_entity_from_container: %", str);
        return str;
    };
}

// Checks if an entity pointer or entity ID is valid, which for now just means non-null and that the ID is in the Entity_Container's hash table.

entity_is_valid :: (container: *Entity_Container, id: Entity_ID) -> bool
{
    found, locator := table_find(*container.id_to_locator, id);
    if !found
        return false;

    return true;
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

// update/render_entities will call the update/render function for each entity in the given Entity_Container, if they have one.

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

net_update_entities :: (container: *Entity_Container)
{
    // No network update to do if we aren't in a lobby.
    if g_CurrentLobby.lobbyID == 0
        return;

    packet      := create_packet(Replicate_Properties_Packet);
    packet.time  = NetworkTimeNow();
    defer free_replicate_properties_packet(*packet);

    isClient := !g_CurrentLobby.isHost;

    #insert #run -> string
    {
        builder: String_Builder;
        for 1..Entity_Types.count-1
            append(*builder, tprint("for *container.%_bucket\n  if it.replicated replicate_entity(it, *packet, true, isClient);\n", to_lower_copy(tprint("%", Entity_Types[it]))));

        str := builder_to_string(*builder);
        return str;
    };

    // Only bother serialising and sending the packet if we actually have entities to replicate.
    if packet.entities.count > 0
    {
        if isClient
            send_packet_to_host(*packet, reliable = false);
        else
            send_packet_to_lobby(*packet, reliable = false);
    }
}

physics_update_entities :: (container: *Entity_Container, physics: *Physics_State, dt: float64)
{
    #insert #run -> string
    {
        builder: String_Builder;
        for 1..Entity_Types.count-1
            append(*builder, tprint("for *container.%_bucket\n  if it.physUpdate\n    it.physUpdate(it, physics, dt);\n", to_lower_copy(tprint("%", Entity_Types[it]))));

        str := builder_to_string(*builder);
        #if CODEGEN_DEBUG log("Generated physics_update_entities: %", str);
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

// destroy_entity will remove an entity from the given Entity_Container by its Entity_ID, if it exists.
destroy_entity :: (container: *Entity_Container, id: Entity_ID)
{
    found, locator := table_find(*container.id_to_locator, id);
    if !found
    {
        log_core_error("Attempted to destroy entity with ID % that does not exist in the container.", id);
        return;
    }

    #insert #run -> string
    {
        builder: String_Builder;
        append(*builder, "if locator.kind == {\n");
        for 1..Entity_Types.count-1
        {
            name := to_lower_copy(tprint("%", Entity_Types[it]));
            append(*builder, tprint("case %;\n  e := bucket_array_find_pointer(*container.%_bucket, locator.locator);\n  free_entity(e);\n  bucket_array_remove(*container.%_bucket, locator.locator);\n  table_remove(*container.id_to_locator, id);\n", EntityNameHash(tprint("%", Entity_Types[it])), name, name));
        }
        append(*builder, "case; return;\n}");

        str := builder_to_string(*builder);
        #if CODEGEN_DEBUG log("Generated destroy_entity: %", str);
        return str;
    };
}

// destroy_entity_container will destroy all entities in the given Entity_Container, and free its memory.

destroy_entity_container :: (container: *Entity_Container)
{
    table_reset(*container.id_to_locator);

    #insert #run -> string
    {
        builder: String_Builder;
        for 1..Entity_Types.count-1
        {
            name := to_lower_copy(tprint("%", Entity_Types[it]));
            append(*builder, tprint("for *container.%_bucket\n{\n  free_entity(it);\n}\nbucket_array_reset(*container.%_bucket);\n", name, name));
        }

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
