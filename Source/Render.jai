Renderer :: struct
{
    game: *Game;
    glContext: SDL_GLContext;
    hue: float;
}

Camera :: struct
{
    position: Vector3;
    rotation: Vector3;
    fov: float;
    nearPlane: float;
    farPlane: float;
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

    log_render("GL Vendor:  %\n", to_string(glGetString(GL_VENDOR)));
    log_render("GL Version: %\n", to_string(glGetString(GL_VERSION)));

    success := SDL_GL_MakeCurrent(game.window, glContext);
    if !success
    {
        log_render_error_box("Failed to make OpenGL context current: %", to_string(SDL_GetError()));
        return false;
    }

    glViewport(0, 0, xx game.windowWidth, xx game.windowHeight);

    if game.args.glDebug
    {
        glEnable(GL_DEBUG_OUTPUT);
        gl_enable_debug_output(game.args.glDebugBreak);
    }

    end := current_time_monotonic();
    log_render("OpenGL context creation took %ms.\n", to_milliseconds(end - now));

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
}

end_frame :: (using renderer: *Renderer)
{
    SDL_GL_SwapWindow(game.window);
}

shutdown_renderer :: (using renderer: *Renderer)
{
    if glContext
    {
        SDL_GL_DestroyContext(glContext);
        glContext = null;
    }
}

euler_to_quaternion :: (euler: Vector3) -> Quaternion
{
    half_pitch := euler.x * 0.5;
    half_yaw   := euler.y * 0.5;
    half_roll  := euler.z * 0.5;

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

transformation_matrix_from_transform :: (transform: *Transform) -> Matrix4
{
    out: Matrix4;
    translate(*out, transform.position);
    out = rotate(out, euler_to_quaternion(transform.rotation));
    scale(*out, transform.scale);
    return out;
}

projection_matrix_from_camera :: (using camera: *Camera, game: *Game) -> Matrix4
{
    aspect := ifx game then cast(float) game.windowWidth / game.windowHeight else 16.0 / 9.0;
    return make_projection_matrix(camera.fov, aspect, camera.nearPlane, camera.farPlane);
}

LOG_SECTION_RENDER := Log_Section.{name = "Render"};

log_render           :: #bake_arguments tremble_log(section = *LOG_SECTION_RENDER);
log_render_box       :: #bake_arguments tremble_log_box(section = *LOG_SECTION_RENDER);
log_render_error     :: #bake_arguments tremble_log_error(section = *LOG_SECTION_RENDER);
log_render_error_box :: #bake_arguments tremble_log_error_box(section = *LOG_SECTION_RENDER);

#scope_file
using gl;

#import "Basic";
#import "Color_Interpolation";
#import "GL";
#import "jai-sdl3";
#import "Math";
#import "Model";
