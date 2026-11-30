World :: struct
{
    entities: Entity_Container;
}

world_update :: (world: *World, dt: float64)
{
    update_entities(*world.entities, dt);
}

world_render :: (world: *World, renderer: *Renderer)
{
    render_entities(*world.entities, renderer);
}

world_destroy :: (world: *World)
{
    destroy_entity_container(*world.entities);
}

world_destroy_all_entities :: (world: *World)
{
    destroy_entity_container(*world.entities);
}

#scope_file
