PropEntity :: struct @Entity
{
    using #as  primEntity: PrimitiveEntity; @FGDIgnore

    model:     Asset_Ref(ModelAsset);          @FGDModel @"?Path to the model asset for this entity."
    materials: [..]Asset_Ref(MaterialAsset);   @"?Materials to use for the model, separated by semicolons."

    update = (e: *Entity, dt: float64)
    {
        using prop := cast(*PropEntity) e;
        prop.transform.rotation.y += xx (10 * dt);
    };

    render = (e: *Entity, renderer: *Renderer)
    {
        prop := cast(*PropEntity) e;

        if (prop.model.asset)
            draw_model(renderer, prop.model.asset, *prop.transform, prop.materials);
    };

    destroy = (e: *Entity)
    {
        using prop := cast(*PropEntity) e;
        array_free(prop.materials);
    };
}

Player :: struct @Entity @Size:-8,0,-8,8,32,8
{
    using #as primEntity: PrimitiveEntity; @FGDIgnore

    camera:    Camera; @FGDIgnore

    local:     bool = true;                   @FGDIgnore
    materials: [..]Asset_Ref(MaterialAsset);  @"?Materials to use for the player model, separated by semicolons."
    model:     Asset_Ref(ModelAsset);         @FGDModel @"?Path to the model for the player."
    health:    float64 = 100;                 @"?Players initial HP."
    speed:     float64 = 5.0;                 @"?Players movement speed, in units per second."
    spectator: bool = false;                  @"?If true, the player will not collide with anything and can fly."

    transform = .{position = .{0, 0, 10}};

    create = (e: *Entity)
    {
        using player := cast(*Player) e;
        log_core("Player entity with ID % created.", player.id);
    };

    update = (e: *Entity, dt: float64)
    {
        using player := cast(*Player) e;
        health -= 10 * dt;

        if key_is_pressed_this_frame(.ESCAPE)
            lock_mouse(false);
        else if mouse_button_pressed_this_frame(SDL_BUTTON_LEFT)
            lock_mouse(true);

        if key_is_pressed_this_frame(.F1)
            log_core("Player position: %, rotation: %", player.transform.position, player.transform.rotation);

        if key_is_pressed(.F2)
            open_map(player.world, get_asset_from_path(MapAsset, "Maps/TexturedTest"));

        delta := mouse_delta();
        camera.rotation.y += -delta.x * 0.02; // mware(@todo): sens
        camera.rotation.y = fmod_cycling(camera.rotation.y, 360.0);
        camera.rotation.x += -delta.y * 0.02;
        camera.rotation.x = clamp(camera.rotation.x, -89, 89);
        transform.rotation.y = camera.rotation.y;
        // log_core("Player rotation: %", transform.rotation);

        if key_is_pressed(.W)
            transform.position += transform_forward(*transform) * (speed * dt);
        if key_is_pressed(.S)
            transform.position -= transform_forward(*transform) * (speed * dt);
        if key_is_pressed(.D)
            transform.position += transform_right(*transform) * (speed * dt);
        if key_is_pressed(.A)
            transform.position -= transform_right(*transform) * (speed * dt);

        if key_is_pressed(.SPACE)
            transform.position.y += xx (speed * 0.5 * dt);
        if key_is_pressed(.LSHIFT)
            transform.position.y -= xx (speed * 0.5 * dt);

        d := mouse_wheel_delta();
        speed += xx (d.y * 5);

        camera.position = transform.position + .{0, 3, 0};
        set_camera(*g_Game.renderer, *player.camera);
    };

    render = (e: *Entity, renderer: *Renderer)
    {
        using player := cast(*Player) e;

        if !local && player.model.asset
            draw_model(renderer, player.model.asset, *player.transform, player.materials);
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
