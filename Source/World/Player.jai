PlayerStartEntity :: struct @Entity @Size:-8,0,-8,8,32,8
{
    using #as primEntity: PrimitiveEntity; @FGDIgnore
}

Player_Look_Rotation :: struct
{
    angles: Vector3;
}

lerp :: (a: Player_Look_Rotation, b: Player_Look_Rotation, t: float32) -> result: Player_Look_Rotation
{
    result: Player_Look_Rotation;
    result.angles.x = lerp_angle(a.angles.x, b.angles.x, t);
    result.angles.y = lerp_angle(a.angles.y, b.angles.y, t);
    result.angles.z = lerp_angle(a.angles.z, b.angles.z, t);
    return result;
}

PlayerEntity :: struct @Entity @Size:-8,0,-8,8,32,8 @FGDIgnore
{
    using #as primEntity: PrimitiveEntity; @FGDIgnore

    camera:    Camera; @FGDIgnore

    replicated = true;

    capsule:   b3Capsule =
    {
        center1 = .{0, 0.5, 0},
        center2 = .{0, 2.7, 0},
        radius = 0.5,
    };                                          @FGDIgnore
    member:       Lobby_Member;                 @Replicated @FGDIgnore
    netUpdateIn:  float64 = 0.0;                @FGDIgnore // Time until the next network update is sent for this player.
    local:        bool = false;                 @FGDIgnore
    grounded:     bool = false;                 @Replicated @OwnerAuth @FGDIgnore
    velocity:     Vector3 = .{0, 0, 0};         @Replicated @OwnerAuth @Interp @FGDIgnore
    lookRot:      Player_Look_Rotation;         @Replicated @OwnerAuth @Interp @FGDIgnore
    eyeline:      Vector3 = .{0, 3, 0};         @"?Offset from the players position to the eyeline, in world units."
    materials:    [..]Asset_Ref(MaterialAsset); @"?Materials to use for the player model, separated by semicolons."
    model:        Asset_Ref(ModelAsset);        @FGDModel @"?Path to the model for the player."
    health:       float64 = 100;                @"?Players initial HP."
    speed:        float64 = 10.0;               @"?Players movement speed, in units per second."
    jumpVelocity: float32 = 7.5;                @"?Initial velocity applied to the player when jumping, in units per second."
    gravityMul:   float32 = 1.5;                @"?Multiplier for the gravity applied to the player."
    // spectator:    bool = false;                 @"?If true, the player will not collide with anything and can fly."

    transform = .{position = .{0, 0, 10}};

    create = (e: *Entity)
    {
        player := cast(*PlayerEntity) e;
        player.model = get_asset_from_path(ModelAsset, "Models/Player");
        array_add(*player.materials, get_asset_from_path(MaterialAsset, "Materials/White"));
    };

    update = (e: *Entity, dt: float64)
    {
        using player := cast(*PlayerEntity) e;

        if g_CurrentLobby.lobbyID == 0 || g_CurrentLobby.isHost
        {
            if player.health <= 0
            {
                respawn_player(player);
                return;
            }
        }

        if !local
        {
            camera.rotation      = lookRot.angles;
            transform.rotation.y = lookRot.angles.y;
            player_sync_body(player);
            return;
        }

        if key_is_pressed_this_frame(.ESCAPE)
            lock_mouse(false);
        else if mouse_button_pressed_this_frame(SDL_BUTTON_LEFT) || mouse_button_pressed_this_frame(SDL_BUTTON_RIGHT)
            lock_mouse(true);

        // Some debug keys.    
        if key_is_pressed_this_frame(.F1)
        {
            log_core("Player position: %, rotation: %", player.transform.position, player.transform.rotation);
            log_core("player id: %", player.id);
        }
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

        if key_is_pressed_this_frame(.M)
        {
            origin := player.camera.position;
            end    := origin + euler_forward(player.camera.rotation) * 1000.0;
            filter := b3DefaultQueryFilter();

            // mware(@todo): Generalise all of this raycasting code into Phyiscs.jai

            RayContext :: struct
            {
                ignoredBodyId: b3BodyId;
                hit: b3RayResult;
            }

            ray_callback :: (shapeId: b3ShapeId, point: b3Pos, normal: b3Vec3, fraction: float32,
                userMaterialId: u64, triIndex: s32, childIndex: s32, ctx: *void) -> float32 #c_call
            {
                rayContext: *RayContext = xx ctx;

                hitBodyId := b3Shape_GetBody(shapeId);
                if hitBodyId == rayContext.ignoredBodyId
                    return -1.0;

                rayContext.hit.hit = true;
                rayContext.hit.shapeId = shapeId;
                rayContext.hit.fraction = fraction;
                rayContext.hit.point = point;
                rayContext.hit.normal = normal;
                rayContext.hit.userMaterialId = userMaterialId;
                rayContext.hit.triangleIndex = triIndex;

                return fraction;
            }

            ctx: RayContext;
            ctx.ignoredBodyId = player.physics;
            b3World_CastRay(player.world.physics.physWorld, vec3_to_b3Vec3(origin), vec3_to_b3Vec3(end), filter, ray_callback, *ctx);

            if ctx.hit.hit
            {
                log_core("Spawning a monkey.");
                monkey := new_entity_in_container(*player.world.entities, PropEntity);
                monkey.primEntity.transform.position = b3Vec3_to_vec3(ctx.hit.point) + (b3Vec3_to_vec3(ctx.hit.normal) * 2);
                monkey.model = get_asset_from_path(ModelAsset, "Models/Suzanne");
                array_add(*monkey.materials, get_asset_from_path(MaterialAsset, "Materials/Suzanne"));
                array_add(*monkey.materials, get_asset_from_path(MaterialAsset, "Materials/SuzanneEyes"));
                world_add_entity(player.world, monkey);
            }
        }

        if mouse_button_pressed_this_frame(SDL_BUTTON_LEFT)
        {
            direction := euler_forward(player.camera.rotation);
            location  := player.camera.position + (direction * 2);

            if g_CurrentLobby.lobbyID == 0 || g_CurrentLobby.isHost
            {
                fire_projectile(player.world, location, direction, player.id);
            }
            else if g_CurrentLobby.lobbyID != 0
            {
                packet := create_packet(Fire_Projectile_Packet);
                packet.position  = location;
                packet.direction = direction;
                packet.shooter   = player.id;
                send_packet_to_host(*packet);
            }
        }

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
        filter.maskBits = ~COLLISION_PLAYER; // mware(@todo): Players shouldn't ignore eachother, but we don't have a good way to ignore ourself right now...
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
        player_sync_body(player);
        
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

        lookRot.angles = camera.rotation;

        netUpdateIn -= dt;
        if !g_CurrentLobby.isHost && g_CurrentLobby.lobbyID != 0 && netUpdateIn <= 0.0
        {
            send_owned_state_to_host(player);
            netUpdateIn = NET_UPDATE_TIMESTEP;
        }

        // Update the camera position to be at the eyeline
        camera.position = transform.position + eyeline;
        set_camera(*g_Game.renderer, *player.camera);
    };

    render = (e: *Entity, renderer: *Renderer)
    {
        player := cast(*PlayerEntity) e;

        if !player.local
        {
            if player.model.asset
                draw_model(renderer, player.model.asset, *player.transform, player.materials);
            textTf := player.transform;
            textTf.position.y += 3.5;
            textTf.scale *= 0.7;
            if renderer.camera
                textTf.rotation = renderer.camera.rotation;
            draw_text(renderer, player.member.name, *textTf, renderer.defaultFont.asset, Vector4.{1, 1, 1, 1});
        }
    };

    destroy = (e: *Entity)
    {
        using player := cast(*PlayerEntity) e;
        array_free(player.materials);
        if physics_body_valid(player.physics)
            b3DestroyBody(player.physics);
    };
}

player_create_body :: (player: *PlayerEntity)
{
    bodyDef := b3DefaultBodyDef();
    bodyDef.type     = .kinematicBody;
    bodyDef.position = vec3_to_b3Vec3(player.transform.position);
    bodyDef.userData = player;
    player.physics   = xx b3CreateBody(player.world.physics.physWorld, *bodyDef);

    shapeDef := b3DefaultShapeDef();
    shapeDef.filter.categoryBits = COLLISION_PLAYER;
    b3CreateCapsuleShape(player.physics, *shapeDef, *player.capsule);
}

player_sync_body :: (player: *PlayerEntity)
{
    if !physics_body_valid(player.physics)
        player_create_body(player);

    // mware(@hack): We can not bother syncing rotation because it's a symmetric capsule...
    b3Body_SetTransform(player.physics, vec3_to_b3Vec3(player.transform.position), b3Body_GetRotation(player.physics));
}

Player_Possess_Packet :: struct @Packet
{
    using #as base: Packet;

    yourPlayer: Entity_ID;
}

handle_player_possess_packet :: (packet: *Player_Possess_Packet)
{
    player := get_entity_from_container(*g_Game.world.entities, packet.yourPlayer);
    if !player || player.kind != .PlayerEntity
    {
        log_core_error("Received Player_Possess_Packet for invalid player entity ID %.", packet.yourPlayer);
        return;
    }
    (cast(*PlayerEntity) player).local = true;
}

free_player_possess_packet :: (packet: *Player_Possess_Packet)
{
    // Nothing to free for this packet type.
}

spawn_players :: (world: *World)
{
    spawn_local_player(world);

    for g_CurrentLobby.members
    {
        if it.steamID != g_LocalSteamID
        {
            spawn_player(world, *it);
            possessPacket := create_packet(Player_Possess_Packet);
            possessPacket.yourPlayer = it.playerEntity;
            send_packet_to_steamid(*possessPacket, it.steamID);
        }
    }
}

spawn_local_player :: (world: *World) -> player: *PlayerEntity
{
    return spawn_player(world, *g_LocalMember);
}

spawn_player :: (world: *World, member: *Lobby_Member) -> player: *PlayerEntity
{
    spawnPoint := get_random_entity_from_container(*world.entities, PlayerStartEntity);
    if !spawnPoint
    {
        log_core_error("Failed to spawn player. No PlayerStartEntity found in the map.");
        return null;
    }

    return spawn_player(world, spawnPoint, member);
}

spawn_player :: (world: *World, spawnPoint: *PlayerStartEntity, member: *Lobby_Member) -> player: *PlayerEntity
{
    player := new_entity_in_container(*world.entities, PlayerEntity);
    if !player
    {
        log_core_error("Failed to spawn player.");
        return null;
    }
    player.transform = spawnPoint.transform;

    p := cast(*PlayerEntity) player;
    p.local = member.steamID == g_LocalSteamID;
    p.owner = member.steamID;
    p.member = member.*;
    member.playerEntity = player.id;
    world_add_entity(world, player);

    return p;
}

respawn_player :: (player: *PlayerEntity)
{
    member := player.member;
    world  := player.world;
    world_destroy_entity(player.world, player.id);
    new := spawn_player(world, *member);
    possessPacket := create_packet(Player_Possess_Packet);
    possessPacket.yourPlayer = new.id;
    send_packet_to_steamid(*possessPacket, member.steamID);
}

Fire_Projectile_Packet :: struct @Packet
{
    using #as base: Packet;

    position:  Vector3;
    direction: Vector3;
    shooter:   Entity_ID;
}

fire_projectile :: (world: *World, position: Vector3, direction: Vector3, shooter: Entity_ID)
{
    projectile := new_entity_in_container(*world.entities, ProjectileEntity);
    projectile.primEntity.transform.position = position;
    projectile.direction = direction;
    projectile.shooter = shooter;
    world_add_entity(world, projectile);
}

handle_fire_projectile_packet :: (packet: *Fire_Projectile_Packet)
{
    fire_projectile(*g_Game.world, packet.position, packet.direction, packet.shooter);
}

free_fire_projectile_packet :: (packet: *Fire_Projectile_Packet)
{
    // Nothing to free for this packet type.
}

ProjectileEntity :: struct @Entity @FGDIgnore
{
    using #as primEntity: PrimitiveEntity; @FGDIgnore

    model:     Asset_Ref(ModelAsset); @FGDModel
    materials: [..]Asset_Ref(MaterialAsset); @FGDIgnore
    direction: Vector3; @FGDIgnore
    speed:     float32 = 40.0; @FGDIgnore
    lifetime:  float32 = 5; @FGDIgnore
    shooter:   Entity_ID; @FGDIgnore

    create = (e: *Entity)
    {
        proj := cast(*ProjectileEntity) e;
        proj.model = get_asset_from_path(ModelAsset, "Models/Bullet");
        array_add(*proj.materials, get_asset_from_path(MaterialAsset, "Materials/White"));
    };

    update = (e: *Entity, dt: float64)
    {
        if g_CurrentLobby.lobbyID != 0 && !g_CurrentLobby.isHost
            return;

        proj := cast(*ProjectileEntity) e;

        proj.lifetime -= xx dt;
        if proj.lifetime <= 0.0
        {
            world_destroy_entity(proj.world, e.id);
            return;
        }

        shooterBody: Physics_Body;
        shooter := get_entity_from_container(*proj.world.entities, proj.shooter);
        if shooter && shooter.kind == .PlayerEntity
            shooterBody = (cast(*PlayerEntity) shooter).physics;

        translation := proj.direction * proj.speed * dt;
        shape: b3ShapeProxy;
        center: b3Vec3;
        shape.points = *center;
        shape.count  = 1;
        shape.radius = 0.25;
        hit := physics_sweep_world(*e.world.physics, *shape, proj.transform.position, translation, shooterBody);

        proj.transform.position += translation * hit.fraction;

        if !hit.hit
            return;

        if b3Shape_GetFilter(hit.shapeId).categoryBits == COLLISION_PLAYER
        {
            player := (cast(*PlayerEntity)b3Body_GetUserData(b3Shape_GetBody(hit.shapeId)));
            if player && player.kind == .PlayerEntity
                player.health -= 25;
        }

        world_destroy_entity(proj.world, e.id);
    };

    render = (e: *Entity, renderer: *Renderer)
    {
        proj := cast(*ProjectileEntity) e;
        draw_model(renderer, proj.model.asset, *proj.transform, proj.materials);
    };

    destroy = (e: *Entity)
    {
        using proj := cast(*ProjectileEntity) e;
        array_free(proj.materials);
    };
}

#scope_file

#import "Basic";
#import "jai-box3d";
