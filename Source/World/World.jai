World :: struct
{
    entities: Entity_Container;
    physics:  Physics_State;

    // Internal state stuff
    timeSinceLastPhysicsUpdate: float64;
    timeSinceLastNetworkUpdate: float64;
}

world_init :: (world: *World) -> success: bool
{
    if !physics_state_init(*world.physics)
        return false;

    return true;
}

world_update :: (world: *World, dt: float64)
{
    world.timeSinceLastPhysicsUpdate += dt;
    world.timeSinceLastNetworkUpdate += dt;

    if world.timeSinceLastPhysicsUpdate >= PHYS_TIMESTEP
    {
        physics_state_step(*world.physics);
        world.timeSinceLastPhysicsUpdate -= PHYS_TIMESTEP;
        physics_update_entities(*world.entities, *world.physics, PHYS_TIMESTEP);
    }

    if world.timeSinceLastNetworkUpdate >= NET_UPDATE_TIMESTEP
    {
        world.timeSinceLastNetworkUpdate -= NET_UPDATE_TIMESTEP;
        if g_CurrentLobby.isHost && g_CurrentLobby.lobbyID != 0
            world_net_update(world);
    }

    update_entities(*world.entities, dt);
}

world_net_update :: (world: *World)
{
    net_update_entities(*world.entities);
}

world_render :: (world: *World, renderer: *Renderer)
{
    render_entities(*world.entities, renderer);
}

world_destroy :: (world: *World)
{
    destroy_entity_container(*world.entities);
    physics_state_destroy(*world.physics);
}

world_destroy_all_entities :: (world: *World)
{
    destroy_entity_container(*world.entities);
}

world_change_map :: (world: *World, map: Asset_Ref(MapAsset))
{
    if g_CurrentLobby.isHost
    {
        packet := create_packet(Map_Change_Packet);
        packet.newMap = get_asset_ref_unresolved(map.asset);
        send_packet_to_lobby(*packet);
    }
    else if g_CurrentLobby.lobbyID != 0
        lobby_leave();

    world_open_map(world, map);
    spawn_players(world);
}

world_open_map :: (world: *World, map: Asset_Ref(MapAsset)) -> success: bool
{
    if !map.asset
    {
        log_core_error("Failed to open map. Map asset is null.");
        return false;
    }

    world_destroy_all_entities(world);
    open_map(world, map);

    return true;
}

world_add_entity :: (world: *World, entity: *Entity)
{
    entity.world = world;
    if g_CurrentLobby.isHost && entity.replicated && !entity.fromMap
    {
        packet := create_packet(Add_Entity_Packet);
        defer free_add_entity_packet(*packet);
        packet.kind     = entity.kind;
        packet.entityID = entity.id;
        props := get_replicated_properties(entity);
        get_replication_data_for_entity(entity, *packet.initialProperties, false);
        send_packet_to_lobby(*packet);
    }
}

NET_UPDATE_TIMESTEP :: 1.0 / 20.0;

#scope_file
