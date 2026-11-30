Physics_State :: struct
{
    physWorld: b3WorldId;
}

physics_state_init :: (state: *Physics_State) -> success: bool
{
    worldDef := b3DefaultWorldDef();
    worldDef.gravity = .{0, -10, 0};

    state.physWorld = b3CreateWorld(*worldDef);
    if !b3World_IsValid(state.physWorld)
    {
        log_physics_error_box("Failed to create physics world.");
        return false;
    }

    log_physics("Created physics world");
    
    return true;
}

physics_state_destroy :: (state: *Physics_State)
{
    if b3World_IsValid(state.physWorld)
    {
        b3DestroyWorld(state.physWorld);
        state.physWorld = .{};
    }
}

LOG_SECTION_PHYSICS := Log_Section.{name = "Physics"};

#scope_file

#import "jai-box3d";
