Renderer :: struct
{
    game:              *Game;
    glContext:         SDL_GLContext;
    currentMaterial:   *MaterialAsset;
    camera:            *Camera;
    vpMatrix:          Matrix4;
    transformsUBO:     GLuint;

    textVerts:         [..]Text_Vertex;
    textBuffer:        GLuint;
    textBufferSize:    s32;

    // Test stuff
    hue: float;

    // Default assets
    defaultMaterial: Asset_Ref(MaterialAsset);
}

Camera :: struct
{
    position:    Vector3;
    rotation:    Vector3;
    verticalFov: float = 90.0;
    nearPlane:   float = 0.1;
    farPlane:    float = 3000.0;
}

Transforms :: struct
{
    mvp:   Matrix4 = Matrix4_Identity;
    model: Matrix4 = Matrix4_Identity;
}

init_renderer :: (using renderer: *Renderer, inGame: *Game) -> bool
{
    game = inGame;
    now := current_time_monotonic();

    glContext = SDL_GL_CreateContext(game.window);
    if !glContext
    {
        log_render_error_box("Failed to create OpenGL context: %", to_string(SDL_GetError()));
        return false;
    }

    gl_load(*gl, xx SDL_GL_GetProcAddress);
    if !glGetString
    {
        log_render_error_box("Failed to load OpenGL functions.");
        return false;
    }

    log_render("GL Vendor:  %", to_string(glGetString(GL_VENDOR)));
    log_render("GL Version: %", to_string(glGetString(GL_VERSION)));

    success := SDL_GL_MakeCurrent(game.window, glContext);
    if !success
    {
        log_render_error_box("Failed to make OpenGL context current: %", to_string(SDL_GetError()));
        return false;
    }

    glViewport(0, 0, xx game.windowWidth, xx game.windowHeight);

    if g_Args.glDebug
    {
        glEnable(GL_DEBUG_OUTPUT);
        gl_enable_debug_output(g_Args.glDebugBreak);
    }

    // Create buffers.
    glGenBuffers(1, *transformsUBO);
    glGenBuffers(1, *textBuffer);
    
    end := current_time_monotonic();
    log_render("OpenGL context creation took %ms.", to_milliseconds(end - now));

    return true;
}

load_default_assets :: (using renderer: *Renderer) -> bool
{
    defaultMaterial = get_asset_from_path(MaterialAsset, "Materials/Default");
    if !defaultMaterial
    {
        log_render_error("Failed to get default material.");
        return false;
    }

    return true;
}

update_viewport :: (using renderer: *Renderer)
{
    glViewport(0, 0, xx game.windowWidth, xx game.windowHeight);
}

begin_frame :: (using renderer: *Renderer)
{
    glViewport(0, 0, xx game.windowWidth, xx game.windowHeight);

    hue += xx game.deltaTime * 60.0;
    hue = fmod_cycling(hue, 360.0);
    r, g, b := hsv_to_rgb(hue, 1.0, 1.0);

    glClearColor(r, g, b, 1.0);
    glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT);

    glEnable(GL_DEPTH_TEST);
    glEnable(GL_CULL_FACE);
    glCullFace(GL_BACK);
}

set_camera :: (using renderer: *Renderer, newCam: *Camera)
{
    camera = newCam;
    proj := projection_matrix_from_camera(camera, g_Game);
    vpMatrix = multiply(proj, view_matrix_from_camera(camera));
}

end_frame :: (using renderer: *Renderer)
{
    currentMaterial = null;
    SDL_GL_SwapWindow(game.window);
}

draw_mesh :: (using renderer: *Renderer, mesh: *Mesh, transform: *Transform, material: *MaterialAsset)
{
    bind_material(renderer, material);

    tfs: Transforms;
    tfs.model = transformation_matrix_from_transform(transform);
    tfs.mvp   = vpMatrix * tfs.model;

    // mware(@todo): this should not be hardcoded - shaders should have metadata that describes what index the transforms UBO is bound to.
    // also, we should have a more generic way to do this
    glBindBufferBase(GL_UNIFORM_BUFFER, 0, transformsUBO);
    glNamedBufferData(transformsUBO, xx size_of(Transforms), *tfs, GL_DYNAMIC_DRAW);

    glBindVertexArray(mesh.vao);
    glDrawElements(GL_TRIANGLES, mesh.indexCount, GL_UNSIGNED_INT, null);
}

draw_model :: (using renderer: *Renderer, model: *ModelAsset, transform: *Transform, materials: []Asset_Ref(MaterialAsset))
{
    for *model.glMeshes
    {
        material := ifx materials && materials.count > it.materialIndex then materials[it.materialIndex].asset else renderer.defaultMaterial.asset;
        draw_mesh(renderer, it, transform, material);
    }
}

shutdown_renderer :: (using renderer: *Renderer)
{
    if textBuffer != 0
        glDeleteBuffers(1, *textBuffer);

    array_free(textVerts);

    if transformsUBO != 0
        glDeleteBuffers(1, *transformsUBO);

    if glContext
    {
        SDL_GL_DestroyContext(glContext);
        glContext = null;
    }
}

euler_to_quaternion :: (euler: Vector3) -> Quaternion
{
    ang := euler;
    ang.x = DegToRad(euler.x);
    ang.y = DegToRad(euler.y);
    ang.z = DegToRad(euler.z);

    half_pitch := ang.x * 0.5;
    half_yaw   := ang.y * 0.5;
    half_roll  := ang.z * 0.5;

    cos_pitch := cos(half_pitch);
    sin_pitch := sin(half_pitch);
    cos_yaw := cos(half_yaw);
    sin_yaw := sin(half_yaw);
    cos_roll := cos(half_roll);
    sin_roll := sin(half_roll);

    q: Quaternion = ---;
    q.w = cos_roll * cos_pitch * cos_yaw + sin_roll * sin_pitch * sin_yaw;
    q.x = cos_roll * sin_pitch * cos_yaw - sin_roll * cos_pitch * sin_yaw;
    q.y = cos_roll * cos_pitch * sin_yaw + sin_roll * sin_pitch * cos_yaw;
    q.z = sin_roll * cos_pitch * cos_yaw - cos_roll * sin_pitch * sin_yaw;

    return q;
}

// Copied from glm: 
// https://github.com/g-truc/glm/blob/6f14f4792a0cde5d0cf2c910506724d61cb95834/glm/gtx/euler_angles.inl#L605
euler_to_rotation_matrix :: (euler: Vector3) -> Matrix4
{
    radEuler := DegToRad(euler);

    out: Matrix4;

    cosYaw   := cos(radEuler.y);
    sinYaw   := sin(radEuler.y);
    cosPitch := cos(radEuler.x);
    sinPitch := sin(radEuler.x);
    cosRoll  := cos(radEuler.z);
    sinRoll  := sin(radEuler.z);

    out._11 = cosYaw * cosRoll + sinYaw * sinPitch * sinRoll;
    out._21 = cosPitch * sinRoll;
    out._31 = -sinYaw * cosRoll + cosYaw * sinPitch * sinRoll;
    out._41 = 0.0;
    out._12 = -cosYaw * sinRoll + sinYaw * sinPitch * cosRoll;
    out._22 = cosPitch * cosRoll;
    out._32 = sinYaw * sinRoll + cosYaw * sinPitch * cosRoll;
    out._42 = 0.0;
    out._13 = sinYaw * cosPitch;
    out._23 = -sinPitch;
    out._33 = cosYaw * cosPitch;
    out._43 = 0.0;
    out._14 = 0.0;
    out._24 = 0.0;
    out._34 = 0.0;
    out._44 = 1.0;

    return out;
}

transformation_matrix_from_transform :: (transform: *Transform) -> Matrix4
{
    translation := make_translation_matrix4(transform.position);
    rotation    := euler_to_rotation_matrix(transform.rotation);
    scale       := make_scale_matrix4(transform.scale);
    
    return translation * rotation * scale;
}

view_matrix_from_camera :: (using camera: *Camera) -> Matrix4
{
    view := Matrix4_Identity;
    view = rotate(view, conjugate(euler_to_quaternion(camera.rotation)));
    view = translate(view, -camera.position);
    return view;
}

projection_matrix_from_camera :: (using camera: *Camera, game: *Game) -> Matrix4
{
    aspect := ifx game then cast(float) game.windowWidth / game.windowHeight else 16.0 / 9.0;
    return make_projection_matrix(DegToRad(camera.verticalFov), aspect, camera.nearPlane, camera.farPlane, 0.0, 0.0, false);
}

LOG_SECTION_RENDER := Log_Section.{name = "Render"};

#scope_file

using gl;

#import "Basic";
#import "Color_Interpolation";
#import "GL"(ENABLE_ALL_EXTENSIONS = true);
#import "jai-sdl3";
#import "Math";
