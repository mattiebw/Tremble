Game :: struct
{
    renderer: Renderer;

    window: *SDL_Window;
    windowWidth, windowHeight: s32;
    fullscreen: bool;

    running: bool;
    shouldRestart: bool;

    lastFrameEnd: Apollo_Time;
    deltaTime: float64;
    dtSamples: [DT_SAMPLES]float;
    dtSampleIndex: s32;
    fpsTimer: float;

    world: World;
}

g_Game: *Game;

GAME_ICON     :: "Textures/Icon";
HELP_TRIGGERS :: string.["-help", "-HELP", "-?"];

init_game :: (using game: *Game) -> bool
{
    log_core("Initializing TREMBLE.");
    g_Game = game;

    if !init_network()
        return false;

    SDL_SetAppMetadata("Tremble", "1.0.0", "tremble");

    success := SDL_Init(.VIDEO | .AUDIO);
    if !success
    {
        log_core_error_box("Failed to initialize SDL: %", to_string(SDL_GetError()));
        return false;
    }

    // Set some OpenGL attributes. We want a core profile, and we want at least OpenGL 4.6.
    SDL_GL_SetAttribute(.CONTEXT_PROFILE_MASK,  SDL_GL_CONTEXT_PROFILE_CORE);
    SDL_GL_SetAttribute(.CONTEXT_MAJOR_VERSION, 4);
    SDL_GL_SetAttribute(.CONTEXT_MINOR_VERSION, 6);
    SDL_GL_SetAttribute(.CONTEXT_FLAGS, xx ifx g_Args.glDebug then SDL_GL_CONTEXT_DEBUG_FLAG else 0);

    flags: SDL_WindowFlags = .HIDDEN | .OPENGL | .RESIZABLE;
    if fullscreen || (g_ArgsWereSet.fullscreen && g_Args.fullscreen)
        flags |= .FULLSCREEN;
    window = SDL_CreateWindow("Tremble", 1280, 720, flags);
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

    load_assets();
    resolve_assets();
    load_default_assets(*renderer);

    // All initialization was successful, so we can now show the window.
    SDL_ShowWindow(window);

    // Set the window icon to our game's icon.
    image := get_asset_from_path(ImageAsset, GAME_ICON);
    if !image || image.asset.width <= 0 || image.asset.height <= 0 || image.asset.channels <= 0
        log_core_error("Failed to load window icon: %", GAME_ICON);
    else
    {
        icon := SDL_CreateSurfaceFrom(image.asset.width, image.asset.height, SDL_PixelFormat.RGBA32, image.asset.data.data, image.asset.width * image.asset.channels);
        if icon == null
            log_core_error("Failed to create window icon surface: %", to_string(SDL_GetError()));
        success = SDL_SetWindowIcon(window, icon);
        if !success
            log_core_error("Failed to set window icon: %", to_string(SDL_GetError()));
        SDL_DestroySurface(icon);
    }

    // Re-sync our fullscreen flag, in case of failure to set fullscreen or if the user specified fullscreen as a command line argument.
    fullscreen = (SDL_GetWindowFlags(window) & SDL_WINDOW_FULLSCREEN) != 0;

    world_init(*world);

    openingMap := get_asset_from_path(MapAsset, "Maps/TexturedTest");
    if !openingMap
    {
        log_core_error_box("Failed to load opening map 'Maps/TexturedTest'.");
        return false;
    }
    open_map(*world, openingMap);

    packet := create_packet(Map_Change_Packet);
    packet.newMap = get_asset_from_path_unresolved(MapAsset, "Maps/TexturedTest");
    builder: String_Builder;
    serialise_packet(*builder, *packet);

    str := builder_to_string(*builder);
    success=, mapChange := deserialise_packet(*str, Map_Change_Packet);
    assert(success);
    assert(mapChange.type == .Map_Change_Packet);
    assert(mapChange.newMap.asset == openingMap.asset);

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
    update_input();
    network_update();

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
                    case SDLK_L;
                        lobby_create(false, 4);
                    case SDLK_J;
                        lobby_join_first();
                }
        }
    }

    update_mouse_delta();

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

    world_update(*world, deltaTime);
}

render_game :: (using game: *Game)
{
    begin_frame(*renderer);

    world_render(*world, *renderer);
    flush_text_batches(*renderer);

    end_frame(*renderer);
}

shutdown_game :: (using game: *Game)
{
    log_core("Shutting down TREMBLE.");

    world_destroy(*world);

    unload_assets();

    shutdown_renderer(*renderer);

    // In case we missed closing the window at the end of run_game, close it here.
    if window != null
    {
        SDL_DestroyWindow(window);
        window = null;
    }

    SDL_Quit();

    shutdown_network();
}

DT_SAMPLES :: 120;
PRINT_FPS_EVERY_N_SECONDS :: 1.0;

LOG_SECTION_CORE := Log_Section.{name = "Core"};

#scope_file

#import "Basic";
#import "Command_Line";
#import "jai-sdl3";
