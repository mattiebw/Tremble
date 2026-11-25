PropEntity :: struct @Entity
{
    using #as primEntity: PrimitiveEntity;

    model: Asset_Ref(ModelAsset);

    update = (e: *Entity, dt: float64)
    {
        using prop := cast(*PropEntity) e;
        prop.transform.rotation.y += xx (0.5 * dt);
    };

    render = (e: *Entity, renderer: *Renderer)
    {
        using prop := cast(*PropEntity) e;
        
    };
}

Player :: struct @Entity
{
    using #as primEntity: PrimitiveEntity;

    camera: Camera;
    health: float64 = 100;

    update = (e: *Entity, dt: float64)
    {
        using player := cast(*Player) e;
        health -= 10 * dt;
        g_Game.renderer.camera = *camera;
        // log_core("Player health: %", player.health);
    };

    destroy = (e: *Entity)
    {
        using player := cast(*Player) e;
        log_core("Player entity with ID % and % HP destroyed.", player.id, player.health);
    };
}

// CameraEntity :: struct @Entity
// {
//     using #as primEntity: PrimitiveEntity;
// 
//     camera: Camera;
// 
//     update = (e: *Entity, dt: float64)
//     {
//         using camEntity := cast(*CameraEntity) e;
//         camEntity.camera.position = camEntity.transform.position;
//         camEntity.camera.rotation = camEntity.transform.rotation;
//     };
// 
//     // render = (e: *Entity, renderer: *Renderer)
//     // {
//     //     using camEntity := cast(*CameraEntity) e;
//     //     renderer.camera = camEntity.camera;
//     // };
// }

#scope_file
