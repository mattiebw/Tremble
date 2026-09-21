Game :: struct
{
    window: *SDL_Window;

    running: bool;
    shouldRestart: bool;
}

init_game :: (using game: *Game) -> bool
{
    log("Initializing TREMBLE.\n", section = *LOG_SECTION_CORE);

    SDL_SetAppMetadata("Tremble", "1.0.0", "tremble");

    success := SDL_Init(.VIDEO | .AUDIO);
    if !success
    {
        log_core_error_box("Failed to initialize SDL: %", to_string(SDL_GetError()));
        return false;
    }

    window = SDL_CreateWindow("Tremble", 1600, 800, .HIDDEN | .OPENGL | .RESIZABLE);
    if window == null
    {
        log_core_error_box("Failed to create window: %\n", to_string(SDL_GetError()));
        shutdown_game(game);
        return false;
    }

    SDL_SetWindowPosition(window, xx SDL_WINDOWPOS_CENTERED(), xx SDL_WINDOWPOS_CENTERED());
    SDL_ShowWindow(window);

    running = true;

    return true;
}

run_game :: (using game: *Game)
{
    while running
    {
        update_game(game);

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
            case .KEY_DOWN; 
                if event.key.key == {
                    case SDLK_ESCAPE; 
                        running = false;
                    case SDLK_R; 
                        shouldRestart = !shouldRestart;
                        log_core("Restart %.\n", ifx shouldRestart then "enabled" else "disabled");
                }
        }
    }
}

shutdown_game :: (using game: *Game)
{
    log("Shutting down TREMBLE.\n");

    // In case we missed closing the window at the end of run_game, close it here.
    if window != null
    {
        SDL_DestroyWindow(window);
        window = null;
    }

    SDL_Quit();
}

LOG_SECTION_CORE := Log_Section.{name = "Core"};

log_core           :: #bake_arguments tremble_log(section = *LOG_SECTION_CORE);
log_core_box       :: #bake_arguments tremble_log_box(section = *LOG_SECTION_CORE);
log_core_error     :: #bake_arguments tremble_log_error(section = *LOG_SECTION_CORE);
log_core_error_box :: #bake_arguments tremble_log_error_box(section = *LOG_SECTION_CORE);

#import "Basic";
#import "jai-sdl3";
