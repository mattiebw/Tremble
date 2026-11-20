//
// Welcome to Tremble!
//
// This file is the main entry point for the game.
//
// We try to keep this file nice and clean. It simply:
//  - Implements the logger
//  - Implements the most outer game loop
//  - Handles restarting
//  - Handles memory debugging
//

// User flags for use with user_flags in log()
Game_Log_Flags :: enum_flags u8
{
    SHOW_MSG_BOX :: 1 << 0;
}

main :: ()
{
    context.logger = tremble_logger;

    log("TREMBLE.");
    #if DEBUG_MEMORY
        log("DEBUG_MEMORY is true; memory debugging is active. Performance will be worse.");

    // Seed the random number generator with the current time.
    newSeed := cast(S128) current_time_consensus();
    random_seed(newSeed);
    log_core("Global PRNG seeded with %", newSeed);

    game: Game;
    context.logger_data = *game;

    firstRun := true;
    while firstRun || game.shouldRestart
    {
        Initialize(*game);
        firstRun = false;
        if !init_game(*game)
            return;
        run_game(*game);
    }

    #if DEBUG_MEMORY {
        log("Checking for memory leaks...");
        report := make_leak_report();
        for report.sorted_summaries
            log("Summary %: %", it_index, it.*);
        log_leak_report(report);
    }
}

tremble_logger :: (message: string, data: *void, info: Log_Info) 
{
    if !message then return;

    to_standard_error := (info.common_flags & .ERROR) != 0;

    if message[message.count-1] != #char "\n" {
        write_strings(message, "\n", to_standard_error = to_standard_error);
    } else {
        write_string(message, to_standard_error = to_standard_error);
    }

    if (info.user_flags & xx Game_Log_Flags.SHOW_MSG_BOX) != 0 {
        SDL_ShowSimpleMessageBox(xx (ifx to_standard_error then SDL_MESSAGEBOX_ERROR else SDL_MESSAGEBOX_INFORMATION), "TREMBLE", to_c_string(message), ifx data then (cast(*Game)data).window else null);
    }
}

// Various log functions that are shorthands for some fairly verbose calls to log().
log_to_bake           :: #procedure_of_call log("I am a string % % %", true, 123, 1.23);
tremble_log           :: #bake_arguments log_to_bake();
tremble_log_box       :: #bake_arguments log_to_bake(user_flags = cast(u32) Game_Log_Flags.SHOW_MSG_BOX);
tremble_log_error     :: #bake_arguments log_to_bake(flags = Log_Flags.ERROR);
tremble_log_error_box :: #bake_arguments log_to_bake(flags = Log_Flags.ERROR, user_flags = cast(u32) Game_Log_Flags.SHOW_MSG_BOX);

#load "Core/Game.jai";
#load "Core/Input.jai";

#load "Render/Render.jai";
#load "Render/Shader.jai";
#load "Render/Model.jai";
#load "Render/Mesh.jai";

#load "World/Entity.jai";
#load "World/World.jai";
#load "World/CommonEntities.jai";

#load "Network/Network.jai";
#load "Network/Steam.jai";

#scope_file

#import "Basic"()(MEMORY_DEBUGGER=DEBUG_MEMORY);
#import "jai-sdl3";
