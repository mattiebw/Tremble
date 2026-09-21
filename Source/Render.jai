Renderer :: struct
{
    game: *Game;
    glContext: SDL_GLContext;
    hue: float;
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
