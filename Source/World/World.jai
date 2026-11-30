World :: struct
{
    entities: Entity_Container;
    physics:  Physics_State;

    // Internal state stuff
    timeSinceLastPhysicsUpdate: float64;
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

    if world.timeSinceLastPhysicsUpdate >= PHYS_TIMESTEP
    {
        physics_state_step(*world.physics);
        world.timeSinceLastPhysicsUpdate -= PHYS_TIMESTEP;
        physics_update_entities(*world.entities, *world.physics, PHYS_TIMESTEP);
    }

    update_entities(*world.entities, dt);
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

#scope_file
