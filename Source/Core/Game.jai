Game :: struct
{
    renderer: Renderer;

    args: GameArgs;
    argsWereSet: Is_Set(GameArgs);
    freeArgs: [..]string;

    window: *SDL_Window;
    windowWidth, windowHeight: s32;
    fullscreen: bool = true;

    running: bool;
    shouldRestart: bool;

    lastFrameEnd: Apollo_Time;
    deltaTime: float64;
    dtSamples: [DT_SAMPLES]float;
    dtSampleIndex: s32;
    fpsTimer: float;

    // Test stuff
    monkeyModel: Model;
    monkeyMeshes: [..]Mesh;
    testShader: Shader;
}

GameArgs :: struct
{
    glDebug      := !DIST;
    glDebugBreak := false;

    fullscreen: bool;
}

HELP_TRIGGERS :: string.["-help", "-HELP", "-?"];

init_game :: (using game: *Game) -> bool
{
    log_core("Initializing TREMBLE.");

    success, args=, argsWereSet=, freeArgs= := parse_arguments(GameArgs, help_triggers = HELP_TRIGGERS);
    if !success
    {
        argsForError := get_command_line_arguments();
        // Skip the first argument, which is the program name.
        // Obviously we now have a memory leak here, but this is a fatal error anyway, so it doesn't matter.
        argsForError.data += 1;
        argsForError.count -= 1;

        if !array_find_any(HELP_TRIGGERS, argsForError)
            log_core_error_box("Failed to parse command line arguments: %", argsForError);

        return false;
    }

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

    flags: SDL_WindowFlags = .HIDDEN | .OPENGL | .RESIZABLE;
    if fullscreen || (argsWereSet.fullscreen && args.fullscreen)
        flags |= .FULLSCREEN;
    window = SDL_CreateWindow("Tremble", 1600, 800, flags);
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

    // Re-sync our fullscreen flag, in case of failure to set fullscreen or if the user specified fullscreen as a command line argument.
    fullscreen = (SDL_GetWindowFlags(window) & SDL_WINDOW_FULLSCREEN) != 0;

    running = true;

    success, testShader = load_shader("Content/Shaders/Test.tsh");
    if !success
    {
        log_render_error("Failed to load test shader.");
        return false;
    }

    success=, error := load_model(*monkeyModel, "Content/Models/Suzanne.tmdl");
    if !success
    {
        log_core_error_box("Failed to load monkey model: %", error);
        return false;
    }
    monkeyMeshes = load_meshes_from_model(*monkeyModel);

    player := new_entity(Player);
    defer destroy_entity(player);
    log_core("Created player entity with kind % and type %. ID: %, HP: %", player.kind, get_entity_type(player), player.id, player.health);
    player2 := new_entity_by_kind(player.kind);
    defer destroy_entity(player2);
    log_core("Created player2 from player kind; has kind % and type %. ID: %, HP: %", player2.kind, get_entity_type(player2), player2.id, (cast(*Player)player2).health);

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
    update_input();

    event: SDL_Event;
    while SDL_PollEvent(*event)
    {
        input_process_event(*event);

        if event.type ==
        {
            case .QUIT; 
                running = false;
            case .WINDOW_RESIZED;
                SDL_GetWindowSize(window, *windowWidth, *windowHeight);
                update_viewport(*renderer);
            case .KEY_DOWN;
                if event.key.key == 
                {
                    case SDLK_ESCAPE; 
                        running = false;
                    case SDLK_F11;
                        // For now, fullscreen is just a toggle for borderless windowed fullscreen. 
                        // Eventually, we should support true fullscreen, monitor selection, etc.
                        newFullscreen := !fullscreen;
                        success := SDL_SetWindowFullscreen(window, newFullscreen);
                        if !success
                            log_core_error("Failed to set fullscreen: %", to_string(SDL_GetError()));
                        else
                        {
                            fullscreen = newFullscreen;
                            log_core("Fullscreen %.", ifx newFullscreen then "enabled" else "disabled");
                        }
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

    for monkeyMeshes
        free_mesh(*it);
    free(monkeyMeshes.data);
    free_model(*monkeyModel);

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

#scope_file

#import "Basic";
#import "Command_Line";
#import "jai-sdl3";
