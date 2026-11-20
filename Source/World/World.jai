World :: struct
{
    entities: Entity_Container;
}

update_world :: (world: *World, dt: float64)
{
    update_entities(*world.entities, dt);
}

render_world :: (world: *World, renderer: *Renderer)
{
    render_entities(*world.entities, renderer);
}

destroy_world :: (world: *World)
{
    destroy_entity_container(*world.entities);
}

#scope_file
