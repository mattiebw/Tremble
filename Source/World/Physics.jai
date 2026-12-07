Physics_State :: struct
{
    physWorld: b3WorldId;
    // recording: *b3Recording;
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

    // state.recording = b3CreateRecording(1024 * 1024 * 128);
    // b3World_StartRecording(state.physWorld, state.recording);

    log_physics("Created physics world");
    
    return true;
}

physics_state_step :: (state: *Physics_State)
{
    b3World_Step(state.physWorld, xx PHYS_TIMESTEP, PHYS_SUBSTEPS);
}

physics_state_destroy :: (state: *Physics_State)
{
    // b3World_StopRecording(state.physWorld);
    // b3SaveRecordingToFile(state.recording, "recording.b3rec");
    // b3DestroyRecording(state.recording);

    if b3World_IsValid(state.physWorld)
    {
        b3DestroyWorld(state.physWorld);
        state.physWorld = .{};
    }
}

Sweep_Result :: struct
{
    ignoredBodyId: b3BodyId;
    hit:           bool;
    fraction:      float32 = 1.0;
    normal:        b3Vec3;
    shapeId:       b3ShapeId;
}

physics_sweep_callback :: (shapeId: b3ShapeId, point: b3Pos, normal: b3Vec3, fraction: float32,
    userMaterialId: u64, triIndex: s32, childIndex: s32, ctx: *void) -> float32 #c_call
{
    result: *Sweep_Result = xx ctx;
    if b3Shape_GetBody(shapeId) == result.ignoredBodyId
        return -1.0;

    result.hit      = true;
    result.fraction = fraction;
    result.normal   = normal;
    result.shapeId  = shapeId;
    return fraction; // clip the cast so we end up with the closest hit
}

physics_sweep_world :: (physics: *Physics_State, shape: *b3ShapeProxy, from: Vector3, translation: Vector3, ignore: b3BodyId) -> Sweep_Result
{
    result: Sweep_Result;
    result.ignoredBodyId = ignore;
    b3World_CastShape(physics.physWorld, vec3_to_b3Vec3(from), shape, vec3_to_b3Vec3(translation), b3DefaultQueryFilter(), physics_sweep_callback, *result);
    return result;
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

vec3_to_b3Vec3 :: inline (v: Vector3) -> b3v: b3Vec3
{
    return .{v.x, v.y, v.z};
}

b3Vec3_to_vec3 :: inline (v: b3Vec3) -> vec: Vector3
{
    return .{v.x, v.y, v.z};
}

b3Vec3_add :: inline (a: b3Vec3, b: b3Vec3) -> c: b3Vec3
{
    return .{a.x + b.x, a.y + b.y, a.z + b.z};
}

b3Vec3_sub :: inline (a: b3Vec3, b: b3Vec3) -> c: b3Vec3
{
    return .{a.x - b.x, a.y - b.y, a.z - b.z};
}

b3Vec3_mul :: inline (a: b3Vec3, b: float32) -> c: b3Vec3
{
    return .{a.x * b, a.y * b, a.z * b};
}

// c_call for convenience in b3d callback functions
operator == :: (a: b3BodyId, b: b3BodyId) -> bool #c_call 
{
    return a.index1     == b.index1
        && a.world0     == b.world0
        && a.generation == b.generation;
}

PHYS_SUBSTEPS: s32 : 4;
PHYS_TIMESTEP: float64 : 1.0 / 60.0;

COLLISION_PLAYER : u64 : 0x2;

LOG_SECTION_PHYSICS := Log_Section.{name = "Physics"};

#scope_file

#import "jai-box3d";
