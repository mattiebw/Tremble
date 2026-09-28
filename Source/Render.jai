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

    success=, shader := load_shader("Content/Shaders/Test.tsh");
    if !success
    {
        log_render_error("Failed to load test shader.");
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

slang_stage_to_gl_stage :: (stage: SlangStage) -> glStage: u32
{
    if stage ==
    {
        case .VERTEX;
            return GL_VERTEX_SHADER;
        case .FRAGMENT;
            return GL_FRAGMENT_SHADER;
        case .COMPUTE;
            return GL_COMPUTE_SHADER;
        case .GEOMETRY;
            return GL_GEOMETRY_SHADER;
        case;
            log("Unknown or unsupported Slang stage: %", stage);
            return GL_INVALID_ENUM;
    }
}

load_shader :: (path: string) -> success: bool, shader: Shader
{
    success, shaderFile := parse_shader_file(path);
    if !success // No need to log as parse_shader_file should do that.
        return false, .{};
    defer free_shader_file(*shaderFile);

    success=, shader := load_shader(*shaderFile);
    return success, shader;
}

load_shader :: (shaderFile: *Shader_File) -> success: bool, shader: Shader 
{
    shader: Shader;

    // A temporary array, used to check for duplicate stages in the shader file.
    addedStages: [..]SlangStage;
    addedStages.allocator = temp;
    array_reserve(*addedStages, shaderFile.stages.count);

    defer for *shaderFile.stages
    {
        if it.shaderId != 0 
            glDeleteShader(it.shaderId);
    }

    for *shaderFile.stages
    {
        if array_find(addedStages, it.stage)
        {
            log_error("Shader file has duplicate stage: %", it.stage);
            return false, shader;
        }

        array_add(*addedStages, it.stage);

        glStage := slang_stage_to_gl_stage(it.stage);
        if glStage == GL_INVALID_ENUM
        {
            log_error("Shader file has unknown or unsupported stage: %", it.stage);
            return false, shader;
        }

        it.shaderId = glCreateShader(glStage);
        if it.shaderId == 0
        {
            log_error("Failed to create OpenGL shader for stage: %", it.stage);
            return false, shader;
        }

        // Clear the OpenGL error state before calling glShaderBinary, as it can set an error if the binary format is not supported.
        while glGetError() != GL_NO_ERROR {}

        glShaderBinary(1, *it.shaderId, GL_SHADER_BINARY_FORMAT_SPIR_V, shaderFile.data.data, xx shaderFile.data.count);
        glSpecializeShader(it.shaderId, temp_c_string(it.entryPoint), 0, null, null);

        error := glGetError();
        if error != GL_NO_ERROR
        {
            log_error("Failed to load shader stage %: OpenGL error code %", it.stage, error);
            return false, shader;
        }

        compiled: s32;
        glGetShaderiv(it.shaderId, GL_COMPILE_STATUS, *compiled);
        if compiled == xx GL_FALSE
        {
            // Ok, compilation failed. Get the error.
            len: s32;
            glGetShaderiv(it.shaderId, GL_INFO_LOG_LENGTH, *len);

            err := talloc_string(len);
            actualLen: u32;
            glGetShaderInfoLog(it.shaderId, xx len, *actualLen, err.data);
            err.count = xx actualLen;
            
            log_error("Failed to compile shader stage %", it.stage);
            log_error("Shader compilation error: %", err);
            return false, shader;
        }
    }

    shader.programId = glCreateProgram();
    if shader.programId == 0
    {
        log_error("Failed to create OpenGL shader program.");
        return false, shader;
    }

    for *shaderFile.stages
    {
        log("Attaching shader stage % to program %", it.stage, shader.programId);
        glAttachShader(shader.programId, it.shaderId);
    }

    log("Linking shader program %", shader.programId);
    glLinkProgram(shader.programId);

    linked: s32;
    glGetProgramiv(shader.programId, GL_LINK_STATUS, *linked);
    if linked == xx GL_FALSE
    {
        // Ok, linking failed. Get the error.
        len: s32;
        glGetProgramiv(shader.programId, GL_INFO_LOG_LENGTH, *len);

        err := talloc_string(len);
        actualLen: u32;
        glGetProgramInfoLog(shader.programId, xx len, *actualLen, err.data);
        err.count = xx actualLen;

        glDeleteProgram(shader.programId);

        log_error("Failed to link shader program.");
        log_error("Shader linking error: %", err);
        return false, shader;
    }

    for *shaderFile.stages
        glDetachShader(shader.programId, it.shaderId);

    return true, shader;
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
#import "Shader";
#import "slang-jai";
