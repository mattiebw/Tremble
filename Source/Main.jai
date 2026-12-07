//
// Welcome to Tremble!
//
// This file is the main entry point for the game.
//
// We try to keep this file nice and clean. It simply:
//  - Implements the logger
//  - Handles command line arguments
//  - Runs tests if requested
//  - Implements the most outer game loop
//  - Handles restarting
//  - Handles memory debugging
//  - Loads all the other source files
//

#placeholder Log_Sections;

LONGEST_LOG_SECTION_NAME :: #run -> int
{
    longest := 0;
    for Log_Sections
        longest = max(longest, it.name.count);
    return longest;
};

GameArgs :: struct
{
    test         := false;
    genFgd       := false;
    glDebug      := !DIST;
    glDebugBreak := false;

    fullscreen: bool;
}

g_Args: GameArgs;
g_ArgsWereSet: Is_Set(GameArgs);
g_FreeArgs: [..]string;

// User flags for use with user_flags in log()
Game_Log_Flags :: enum_flags u8
{
    SHOW_MSG_BOX :: 1 << 0;
}

main :: ()
{
    context.logger = tremble_logger;

    success, g_Args=, g_ArgsWereSet=, g_FreeArgs= := parse_arguments(GameArgs, help_triggers = HELP_TRIGGERS);
    if !success
    {
        argsForError := get_command_line_arguments();
        // Skip the first argument, which is the program name.
        // Obviously we now have a memory leak here, but this is a fatal error anyway, so it doesn't matter.
        argsForError.data += 1;
        argsForError.count -= 1;

        if !array_find_any(HELP_TRIGGERS, argsForError)
            log_core_error_box("Failed to parse command line arguments: %", argsForError);

        return;
    }

    log_core("TREMBLE.");
    #if DEBUG_MEMORY
    {
        log_core("DEBUG_MEMORY is true; memory debugging is active. Performance will be worse.");
        defer
        {
            log_core("Checking for memory leaks...");
            report := make_leak_report();
            for report.sorted_summaries
                log_core_error("Summary %: %", it_index, it.*);
            log_leak_report(report);
        }
    }

    // Seed the random number generator with the current time.
    newSeed := cast(S128) current_time_consensus();
    random_seed(newSeed);
    log_core("Global PRNG seeded with %", newSeed);

    if g_Args.test
    {
        #if WITH_TESTS
            run_tests();
        else
            log_core_error_box("TREMBLE was not built with tests enabled. When building, pass -tests to the metaprogram arguments (so after a '-' by itself).");
        return;
    }

    if g_Args.genFgd
    {
        fgd_export("Tremble.fgd");
        return;
    }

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

    array_reset(*g_FreeArgs);
}

SPACES :: "                                                      "; // A bunch of spaces that we can use for padding in log messages.

tremble_logger :: (message: string, data: *void, info: Log_Info) 
{
    if !message then return;

    // Temporarily set the logger to the default logger, so that we don't get infinite recursion if one of the functions we call here logs a message.
    context.logger = runtime_support_default_logger;

    to_standard_error := (info.common_flags & .ERROR) != 0;

    msg := message;
    if info.section != null
        msg = tprint("%:% %", info.section.name, string.{data = SPACES.data, count = min(LONGEST_LOG_SECTION_NAME - info.section.name.count, SPACES.count)}, message);

    print_color(msg, to_standard_error = to_standard_error, color = ifx to_standard_error then .RED else .WHITE);
    if msg[message.count-1] != #char "\n"
        write_string("\n", to_standard_error = to_standard_error);

    if (info.user_flags & xx Game_Log_Flags.SHOW_MSG_BOX) != 0
    {
        SDL_ShowSimpleMessageBox(
            xx (ifx to_standard_error then SDL_MESSAGEBOX_ERROR else SDL_MESSAGEBOX_INFORMATION),
            "TREMBLE",
            msg.data,
            ifx data then (cast(*Game)data).window else null);
    }

    context.logger = tremble_logger;
}

// Various log functions that are shorthands for some fairly verbose calls to log().
log_to_bake           :: #procedure_of_call log("I am a string % % %", true, 123, 1.23);
tremble_log           :: #bake_arguments log_to_bake();
tremble_log_box       :: #bake_arguments log_to_bake(user_flags = cast(u32) Game_Log_Flags.SHOW_MSG_BOX);
tremble_log_error     :: #bake_arguments log_to_bake(flags = Log_Flags.ERROR);
tremble_log_error_box :: #bake_arguments log_to_bake(flags = Log_Flags.ERROR, user_flags = cast(u32) Game_Log_Flags.SHOW_MSG_BOX);

#load "Core/Game.jai";
#load "Core/Input.jai";

#load "Asset/Asset.jai";

#if !DIST
{
    #load "Asset/Cooking/AssetCooking.jai";   
}

#load "Render/Render.jai";
#load "Render/Shader.jai";
#load "Render/ShaderFile.jai";
#load "Render/Model.jai";
#load "Render/Mesh.jai";
#load "Render/Texture.jai";
#load "Render/Material.jai";
#load "Render/Font.jai";

#load "World/Entity.jai";
#load "World/World.jai";
#load "World/Map.jai";
#load "World/CommonEntities.jai";
#load "World/Player.jai";
#load "World/FGD.jai";
#load "World/Physics.jai";
#load "World/JumpPad.jai";

#load "Network/Network.jai";
#load "Network/Steam.jai";
#load "Network/Packets.jai";
#load "Network/Replication.jai";

#if WITH_TESTS || JAILS
{
    #load "Test/Test.jai";
}

#scope_file

#import "Basic"()(MEMORY_DEBUGGER=DEBUG_MEMORY);
#import "jai-sdl3";
#import "Print_Color";
