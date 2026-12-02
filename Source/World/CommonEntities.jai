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

    capsule:   b3Capsule =
    {
        center1 = .{0, 0.5, 0},
        center2 = .{0, 2.7, 0},
        radius = 0.5,
    };                                        @FGDIgnore
    local:     bool = true;                   @FGDIgnore
    eyeline:   Vector3 = .{0, 3, 0};          @"?Offset from the players position to the eyeline, in world units."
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

        if !local
            return;

        if key_is_pressed_this_frame(.ESCAPE)
            lock_mouse(false);
        else if mouse_button_pressed_this_frame(SDL_BUTTON_LEFT)
            lock_mouse(true);

        // Some debug keys.    
        if key_is_pressed_this_frame(.F1)
            log_core("Player position: %, rotation: %", player.transform.position, player.transform.rotation);
        if key_is_pressed(.F2) // Reload the map.
            open_map(player.world, get_asset_from_path(MapAsset, "Maps/TexturedTest"));

        // Update camera rotation based on mouse movement.
        delta := mouse_delta();
        camera.rotation.y += -delta.x * 0.02; // mware(@todo): sens
        camera.rotation.y = fmod_cycling(camera.rotation.y, 360.0);
        camera.rotation.x += -delta.y * 0.02;
        camera.rotation.x = clamp(camera.rotation.x, -89, 89);
        transform.rotation.y = camera.rotation.y; // The player takes the yaw rotation of the camera, but not the pitch.

        // Update player movement based on input.
        playerMovement: Vector3;
        if key_is_pressed(.W)
            playerMovement += transform_forward(*transform);
        if key_is_pressed(.S)
            playerMovement -= transform_forward(*transform);
        if key_is_pressed(.D)
            playerMovement += transform_right(*transform);
        if key_is_pressed(.A)
            playerMovement -= transform_right(*transform);
        playerMovement = normalize(playerMovement) * (speed * dt);

        

        // Update the camera position to be at the eyeline
        camera.position = transform.position + eyeline;
        set_camera(*g_Game.renderer, *player.camera);
    }

    // update = (e: *Entity, dt: float64)
    // {
    //     using player := cast(*Player) e;
    //     health -= 10 * dt;
// 
    //     if key_is_pressed_this_frame(.ESCAPE)
    //         lock_mouse(false);
    //     else if mouse_button_pressed_this_frame(SDL_BUTTON_LEFT)
    //         lock_mouse(true);
// 
    //     if key_is_pressed_this_frame(.F1)
    //         log_core("Player position: %, rotation: %", player.transform.position, player.transform.rotation);
// 
    //     if key_is_pressed(.F2)
    //         open_map(player.world, get_asset_from_path(MapAsset, "Maps/TexturedTest"));
// 
    //     delta := mouse_delta();
    //     camera.rotation.y += -delta.x * 0.02; // mware(@todo): sens
    //     camera.rotation.y = fmod_cycling(camera.rotation.y, 360.0);
    //     camera.rotation.x += -delta.y * 0.02;
    //     camera.rotation.x = clamp(camera.rotation.x, -89, 89);
    //     transform.rotation.y = camera.rotation.y;
// 
    //     playerMovement: Vector3;
// 
    //     playerMovement.y -= xx (9.81 * dt); // gravity
// 
    //     if key_is_pressed(.W)
    //         playerMovement += transform_forward(*transform) * (speed * dt);
    //     if key_is_pressed(.S)
    //         playerMovement -= transform_forward(*transform) * (speed * dt);
    //     if key_is_pressed(.D)
    //         playerMovement += transform_right(*transform) * (speed * dt);
    //     if key_is_pressed(.A)
    //         playerMovement -= transform_right(*transform) * (speed * dt);
// 
    //     capsule.center1.x = 0;
    //     capsule.center1.y = 0.5;
    //     capsule.center1.z = 0;
    //     capsule.center2.x = 0;
    //     capsule.center2.y = 2.7;
    //     capsule.center2.z = 0;
// 
    //     filter := b3DefaultQueryFilter();
    //     fraction := b3World_CastMover(player.world.physics.physWorld, vec3_to_b3Vec3(transform.position), *capsule, vec3_to_b3Vec3(playerMovement), filter, null, null);
    //     safe := playerMovement * fraction;
// 
    //     // mware(@todo): Yuck - we need to make some overloads.
    //     capsule.center1.x += safe.x;
    //     capsule.center1.y += safe.y;
    //     capsule.center1.z += safe.z;
    //     capsule.center2.x += safe.x;
    //     capsule.center2.y += safe.y;
    //     capsule.center2.z += safe.z;
// 
    //     MAX_PLANES :: 16;
    //     Plane_Callback_Data :: struct
    //     {
    //         planes: [MAX_PLANES]b3CollisionPlane;
    //         planeCount: s32 = 0;
    //     }
// 
    //     plane_callback :: (shapeId: b3ShapeId, plane: *b3PlaneResult, planeCount: s32, _context: *void) -> bool #c_call
    //     {
    //         push_context
    //         {
    //             data := cast(*Plane_Callback_Data) _context;
    //             data.planeCount = min(planeCount, MAX_PLANES);
    //             for 0..data.planeCount-1
    //             {
    //                 data.planes[it].plane = plane[it].plane;
    //                 data.planes[it].pushLimit = FLOAT32_MAX;
    //                 data.planes[it].clipVelocity = true;
    //             }
    //         }
    //         return true;
    //     }
// 
    //     planes: Plane_Callback_Data;
    //     b3World_CollideMover(player.world.physics.physWorld, vec3_to_b3Vec3(transform.position), *capsule, filter, plane_callback, *planes);
    //     
    //     solveResult := b3SolvePlanes(.{0, 0, 0}, planes.planes.data, planes.planeCount);
// 
    //     capsule.center1.x += solveResult.delta.x;
    //     capsule.center1.y += solveResult.delta.y;
    //     capsule.center1.z += solveResult.delta.z;
    //     capsule.center2.x += solveResult.delta.x;
    //     capsule.center2.y += solveResult.delta.y;
    //     capsule.center2.z += solveResult.delta.z;
// 
    //     clipped := b3ClipVector(vec3_to_b3Vec3(playerMovement), planes.planes.data, planes.planeCount);
// 
    //     transform.position.x += safe.x + clipped.x;
    //     transform.position.y += safe.y + clipped.y;
    //     transform.position.z += safe.z + clipped.z;
// 
    //     // if key_is_pressed(.SPACE)
    //     //     transform.position.y += xx (speed * 0.5 * dt);
    //     // if key_is_pressed(.LSHIFT)
    //     //     transform.position.y -= xx (speed * 0.5 * dt);
// 
    //     d := mouse_wheel_delta();
    //     speed += xx (d.y * 5);
// 
    //     camera.position = transform.position + .{0, 3, 0};
    //     set_camera(*g_Game.renderer, *player.camera);
    // };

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

#import "jai-box3d";
