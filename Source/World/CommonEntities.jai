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

        w, h := measure_string(renderer.defaultFont.asset, "Monkey");
        textTf := prop.transform;
        textTf.position.y += 2.0;
        draw_text(renderer, "Monkey", *textTf, renderer.defaultFont.asset, Vector4.{1, 1, 1, 1});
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
    };                                          @FGDIgnore
    local:        bool = true;                  @FGDIgnore
    grounded:     bool = false;                 @FGDIgnore
    velocity:     Vector3 = .{0, 0, 0};         @FGDIgnore
    eyeline:      Vector3 = .{0, 3, 0};         @"?Offset from the players position to the eyeline, in world units."
    materials:    [..]Asset_Ref(MaterialAsset); @"?Materials to use for the player model, separated by semicolons."
    model:        Asset_Ref(ModelAsset);        @FGDModel @"?Path to the model for the player."
    health:       float64 = 100;                @"?Players initial HP."
    speed:        float64 = 10.0;               @"?Players movement speed, in units per second."
    jumpVelocity: float32 = 7.5;                @"?Initial velocity applied to the player when jumping, in units per second."
    gravityMul:   float32 = 1.5;                @"?Multiplier for the gravity applied to the player."
    spectator:    bool = false;                 @"?If true, the player will not collide with anything and can fly."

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
        if key_is_pressed_this_frame(.F2)
            world_change_map(player.world, get_asset_from_path(MapAsset, "Maps/TexturedTest"));
        if key_is_pressed_this_frame(.F3)
            world_change_map(player.world, get_asset_from_path(MapAsset, "Maps/SecondaryMap"));
        if key_is_pressed_this_frame(.F4)
        {
            handshakePacket := create_packet(Handshake_Packet);
            handshakePacket.sourceId = g_LocalSteamID;
            send_packet_to_lobby(*handshakePacket);
        }

        // Update camera rotation based on mouse movement.
        mouseDelta := mouse_delta();
        camera.rotation.y += -mouseDelta.x * 0.02; // mware(@todo): sens
        camera.rotation.y = fmod_cycling(camera.rotation.y, 360.0);
        camera.rotation.x += -mouseDelta.y * 0.02;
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
        playerMovement = normalize(playerMovement) * speed;

        if !grounded
            playerMovement *= 0.8; // Reduce movement speed slightly in the air.

        // Update velocity based on input
        velocity.x = playerMovement.x;
        velocity.z = playerMovement.z;

        // Allow jumping if the player is grounded
        if key_is_pressed(.SPACE) && grounded
            velocity.y = jumpVelocity;

        // Add gravity
        velocity.y -= xx (9.81 * dt * gravityMul);

        MAX_PLANES :: 16;
        Plane_Callback_Data :: struct
        {
            planes: [MAX_PLANES]b3CollisionPlane;
            planeCount: s32 = 0;
        }

        plane_callback :: (shapeId: b3ShapeId, plane: *b3PlaneResult, planeCount: s32, _context: *void) -> bool #c_call
        {
            push_context
            {
                data := cast(*Plane_Callback_Data) _context;
                toAdd := min(planeCount, MAX_PLANES - data.planeCount);
                if toAdd > 0
                {
                    for 0..toAdd-1
                    {
                        data.planes[data.planeCount + it].plane = plane[it].plane;
                        data.planes[data.planeCount + it].pushLimit = FLOAT32_MAX;
                        data.planes[data.planeCount + it].clipVelocity = true;
                    }
                    data.planeCount += toAdd;
                }
            }
            return true;
        }

        filter := b3DefaultQueryFilter();
        target := velocity * dt;
        delta: b3Vec3;
        planes: Plane_Callback_Data;
        origin := vec3_to_b3Vec3(transform.position);
        for 0..5
        {
            mover := capsule;
            mover.center1 = b3Vec3_add(mover.center1, delta);
            mover.center2 = b3Vec3_add(mover.center2, delta);

            // Gather planes that the player capsule is colliding with.
            planes.planeCount = 0;
            b3World_CollideMover(player.world.physics.physWorld, origin, *mover, filter, plane_callback, *planes);

            // Solve the planes to get the final movement delta for this frame
            remainder := b3Vec3.{target.x - delta.x, target.y - delta.y, target.z - delta.z};
            solveResult := b3SolvePlanes(remainder, planes.planes.data, planes.planeCount);
            
            fraction := b3World_CastMover(player.world.physics.physWorld, origin, *mover, solveResult.delta, filter, null, null);
            delta = b3Vec3_add(delta, b3Vec3_mul(solveResult.delta, fraction));
        }

        transform.position += b3Vec3_to_vec3(delta);
        
        // Check if the player is grounded; if one of the planes has a normal with a sufficiently upward-facing y component, we consider the player to be grounded.
        // Also check if the player has hit a ceiling, so we can stop upward movement if they have.
        grounded =  false;
        ceiling  := false;
        for 0..planes.planeCount-1
        {
            plane := *planes.planes[it];
            if plane.plane.normal.y > 0.7
                grounded = true;
            else if plane.plane.normal.y < -0.7
                ceiling = true;
        }

        if grounded && velocity.y < 0
            velocity.y = 0;
        if ceiling && velocity.y > 0
            velocity.y = 0;

        // Update the camera position to be at the eyeline
        camera.position = transform.position + eyeline;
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
        array_free(player.materials);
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
