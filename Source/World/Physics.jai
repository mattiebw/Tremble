Physics_State :: struct
{
    physWorld: b3WorldId;
}

Physics_Body :: #type,isa b3BodyId;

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

physics_state_step :: (state: *Physics_State)
{
    b3World_Step(state.physWorld, xx PHYS_TIMESTEP, PHYS_SUBSTEPS);
}

physics_state_destroy :: (state: *Physics_State)
{
    if b3World_IsValid(state.physWorld)
    {
        b3DestroyWorld(state.physWorld);
        state.physWorld = .{};
    }
}

physics_body_valid :: inline (body: Physics_Body) -> valid: bool
{
    return b3Body_IsValid(body);
}

physics_body_destroy :: (body: Physics_Body)
{
    if physics_body_valid(body)
        b3DestroyBody(body);
}

PHYS_SUBSTEPS: s32 : 4;
PHYS_TIMESTEP: float64 : 1.0 / 60.0;

LOG_SECTION_PHYSICS := Log_Section.{name = "Physics"};

#scope_file

#import "jai-box3d";
