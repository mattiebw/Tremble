Game :: struct
{
    renderer: Renderer;

    args: GameArgs;
    freeArgs: [..]string;

    window: *SDL_Window;
    windowWidth, windowHeight: s32;

    running: bool;
    shouldRestart: bool;

    lastFrameEnd: Apollo_Time;
    deltaTime: float64;
    dtSamples: [DT_SAMPLES]float;
    dtSampleIndex: s32;
    fpsTimer: float;
}

GameArgs :: struct
{
    glDebug      := !DIST;
    glDebugBreak := false;
}

init_game :: (using game: *Game) -> bool
{
    log_core("Initializing TREMBLE.");

    success, args=, _, freeArgs= := parse_arguments(GameArgs);
    if !success // Log an error here, but it's not fatal.
        log_core_error("Failed to parse application arguments.");

    SDL_SetAppMetadata("Tremble", "1.0.0", "tremble");

    success = SDL_Init(.VIDEO | .AUDIO);
    if !success
    {
        log_core_error_box("Failed to initialize SDL: %", to_string(SDL_GetError()));
        return false;
    }

    // Set some OpenGL attributes. We want a core profile, and we want at least OpenGL 4.6.
    SDL_GL_SetAttribute(.CONTEXT_PROFILE_MASK,  SDL_GL_CONTEXT_PROFILE_CORE);
    SDL_GL_SetAttribute(.CONTEXT_MAJOR_VERSION, 4);
    SDL_GL_SetAttribute(.CONTEXT_MINOR_VERSION, 6);
    SDL_GL_SetAttribute(.CONTEXT_FLAGS, xx ifx game.args.glDebug then SDL_GL_CONTEXT_DEBUG_FLAG else 0);

    window = SDL_CreateWindow("Tremble", 1600, 800, .HIDDEN | .OPENGL | .RESIZABLE);
    if window == null
    {
        log_core_error_box("Failed to create window: %", to_string(SDL_GetError()));
        shutdown_game(game);
        return false;
    }

    SDL_SetWindowPosition(window, xx SDL_WINDOWPOS_CENTERED(), xx SDL_WINDOWPOS_CENTERED());
    SDL_GetWindowSize(window, *windowWidth, *windowHeight);

    if !init_renderer(*renderer, game)
    {
        // No need to log an error here, as init_renderer already does that.
        shutdown_game(game);
        return false;
    }

    // All initialization was successful, so we can now show the window.
    SDL_ShowWindow(window);

    running = true;

    return true;
}

run_game :: (using game: *Game)
{
    lastFrameEnd = current_time_monotonic();

    while running
    {
        update_game(game);
        render_game(game);

        // Every frame, we reset the temporary storage. This is a simple way to manage memory for things that are only needed for a single frame.
        reset_temporary_storage();
    }

    // Close the window immediately, so that longer shutdown operations don't leave the window open and unresponsive.
    if window != null
    {
        SDL_DestroyWindow(window);
        window = null;
    }

    shutdown_game(game);
}

update_game :: (using game: *Game)
{
    event: SDL_Event;
    while SDL_PollEvent(*event)
    {
        if event.type ==
        {
            case .QUIT; 
                running = false;
            case .WINDOW_RESIZED;
                SDL_GetWindowSize(window, *windowWidth, *windowHeight);
                update_viewport(*renderer);
            case .KEY_DOWN; 
                if event.key.key == {
                    case SDLK_ESCAPE; 
                        running = false;
                    case SDLK_R; 
                        shouldRestart = !shouldRestart;
                        log_core("Restart %.", ifx shouldRestart then "enabled" else "disabled");
                }
        }
    }

    end := current_time_monotonic();
    deltaTime = to_float64_seconds(end - lastFrameEnd);
    lastFrameEnd = end;

    dtSamples[dtSampleIndex] = xx deltaTime;
    dtSampleIndex = (dtSampleIndex + 1) % DT_SAMPLES;
    fpsTimer += xx deltaTime;

    if fpsTimer >= PRINT_FPS_EVERY_N_SECONDS
    {
        sum := 0.0;
        for dtSamples
            sum += it;
        avg := sum / DT_SAMPLES;
        prevTrailingWidth := context.print_style.default_format_float.trailing_width;
        context.print_style.default_format_float.trailing_width = 0;
        log_core("FPS: %", 1.0 / avg);
        context.print_style.default_format_float.trailing_width = prevTrailingWidth;
        fpsTimer = 0.0;
    }
}

render_game :: (using game: *Game)
{
    begin_frame(*renderer);

    // TODO(mware): Add rendering code here.

    end_frame(*renderer);
}

shutdown_game :: (using game: *Game)
{
    log("Shutting down TREMBLE.");

    shutdown_renderer(*renderer);

    // In case we missed closing the window at the end of run_game, close it here.
    if window != null
    {
        SDL_DestroyWindow(window);
        window = null;
    }

    SDL_Quit();

    array_reset(*freeArgs);
}

DT_SAMPLES :: 120;
PRINT_FPS_EVERY_N_SECONDS :: 1.0;

LOG_SECTION_CORE := Log_Section.{name = "Core"};

log_core           :: #bake_arguments tremble_log(section = *LOG_SECTION_CORE);
log_core_box       :: #bake_arguments tremble_log_box(section = *LOG_SECTION_CORE);
log_core_error     :: #bake_arguments tremble_log_error(section = *LOG_SECTION_CORE);
log_core_error_box :: #bake_arguments tremble_log_error_box(section = *LOG_SECTION_CORE);

#import "Basic";
#import "Command_Line";
#import "jai-sdl3";
