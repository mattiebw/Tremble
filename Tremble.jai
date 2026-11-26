//
// Tremble.
//
// Make sure you've cloned the repository recursively, as we use GitHub submodules for dependencies.
//
// If it's your first time building, pass -setup, like so:
//     jai Tremble.jai - -setup
// If you're using a script like br.bat, then it would look like:
//     br - -setup
// This will do some required setup.
// 

SETUP_DIR          :: "Temp";

EXE_NAME           :: "Tremble";
OUTPUT_DIR         :: "Build";
INTERMEDIATE_DIR   :: "Build/Intermediates";

COOK_TIMES_MAGIC   :: 0x54414354; // "TACT", Tremble Asset Cook Times
COOK_TIMES_FILE    :: "Build/AssetCookTimes.bin";
CONTENT_DIR        :: "Content";
COOKED_CONTENT_DIR :: "Build/Content";

Asset_Cook_Info :: struct
{
    inPath:   string;
    outPath:  string;
    hasMeta:  bool;
    meta:     JSON_Value;
    errors:   [..]string;
    warnings: [..]string;
}

Asset_Cooker_Create_Func :: #type () -> state: *void;
Asset_Cooker_Free_Func   :: #type (state: *void) -> success: bool;
Asset_Cooker_Cook_Func   :: #type (cookerState: *void, info: *Asset_Cook_Info) -> success: bool;

Meta_Mode :: enum u8
{
    NONE;
    OPTIONAL;
    REQUIRED;
}

Asset_Cooker_Info :: struct
{
    create:      Asset_Cooker_Create_Func;
    free:        Asset_Cooker_Free_Func;
    cooker:      Asset_Cooker_Cook_Func;
    state:       *void;
    metaMode:    Meta_Mode = .NONE;
    initialized: bool = false;
}

ASSET_COOKER_SHADER: Asset_Cooker_Info : .{
    create    = shader_processor_init,
    free      = shader_processor_free,
    cooker    = shader_processor_cook,
    state     = null,
    metaMode  = .NONE,
};

ASSET_COOKER_MODEL: Asset_Cooker_Info : .{
    create    = null,
    free      = null,
    cooker    = model_processor_cook,
    state     = null,
    metaMode  = .NONE,
};

ASSET_COOKER_TEXTURE: Asset_Cooker_Info : .{
    create    = null,
    free      = null,
    cooker    = texture_processor_cook,
    state     = null,
    metaMode  = .OPTIONAL,
};

ASSET_COOKER_MATERIAL: Asset_Cooker_Info : .{
    create    = null,
    free      = null,
    cooker    = material_processor_cook,
    state     = null,
    metaMode  = .NONE,
};

get_asset_cookers :: () -> Table(string, *Asset_Cooker_Info)
{
    table: Table(string, *Asset_Cooker_Info);

    table_add(*table, "png",   *ASSET_COOKER_TEXTURE);
    table_add(*table, "jpg",   *ASSET_COOKER_TEXTURE);

    table_add(*table, "slang", *ASSET_COOKER_SHADER);

    table_add(*table, "gltf",  *ASSET_COOKER_MODEL);
    table_add(*table, "glb",   *ASSET_COOKER_MODEL);

    table_add(*table, "mat",   *ASSET_COOKER_MATERIAL);

    return table;
};

IGNORE_EXTENSIONS :: string.["meta"];

printCodegenDebug := false;
codegenInfo: struct
{
    entityTypes:  [..]Code_Struct;
    assetTypes:   [..]Code_Struct;
    assetLoaders: [..]Code_Procedure_Header;
    tests:        [..]Code_Procedure_Header;
    logSections:  [..]Code_Declaration;
}

#run build();

build :: ()
{
    set_build_options_dc(.{do_output = false});
    rootOptions := get_build_options();

    make_directory_if_it_does_not_exist(SETUP_DIR);
    defer delete_directory(SETUP_DIR);

    if array_find(rootOptions.compile_time_command_line, "-setup")
        do_initial_setup();

    w := compiler_create_workspace("Tremble");

    options := get_build_options(w);
    copy_commonly_propagated_fields(get_build_options(), *options);
    #if #exists(JAILS_DIAGNOSTICS_BUILD) options.output_type = .NO_OUTPUT;
    #if #exists(JAILS_DIAGNOSTICS_BUILD) options.write_added_strings = false;

    options.output_executable_name = EXE_NAME;
    options.output_path            = OUTPUT_DIR;
    options.intermediate_path      = INTERMEDIATE_DIR;

    genTB             := array_find(rootOptions.compile_time_command_line, "-gen_tb");
    isDist            := array_find(rootOptions.compile_time_command_line, "-dist");
    memDbg            := array_find(rootOptions.compile_time_command_line, "-memdbg");
    cleanCook         := array_find(rootOptions.compile_time_command_line, "-clean_cook");
    cleanBin          := array_find(rootOptions.compile_time_command_line, "-clean_bin");
    printCodegenDebug  = array_find(rootOptions.compile_time_command_line, "-codegendbg");

    if array_find(rootOptions.compile_time_command_line, "-clean")
    {
        cleanCook = true;
        cleanBin = true;
    }

    #if #exists(JAILS_DIAGNOSTICS_BUILD)
        withTests := true;
    else
        withTests := array_find(rootOptions.compile_time_command_line, "-test");
    
    if cleanCook
    {
        print_color("Cleaning cooked assets...\n", color = Console_Color.WHITE);
        delete_directory(COOKED_CONTENT_DIR);
        file_delete(COOK_TIMES_FILE);
    }

    if !array_find(rootOptions.compile_time_command_line, "-skip_cook")
        cook_assets(cleanCook);
    
    #if OS == .WINDOWS
    {
        if (isDist)
        {
            // If it's a Windows dist build, set the subsystem to Windows 
            // to prevent a console from being created on launch.
            linkerArgs: [..]string;
            // We leak linkerArgs... but oh well. It's just a build script.
            for options.additional_linker_arguments
                array_add(*linkerArgs, it);
            array_add(*linkerArgs, "/SUBSYSTEM:windows");
            array_add(*linkerArgs, "/ENTRY:mainCRTStartup");
            options.additional_linker_arguments = linkerArgs;
        }
    }

    // Add our Modules directory as a module import path.
    // options.import_path is non-resizable, so we'll have to make our own 
    // resizable array and copy existing values into it.
    importPaths: [..]string;
    defer free(importPaths.data);
    for options.import_path
        array_add(*importPaths, it);
    array_add(*importPaths, "Modules");
    options.import_path = importPaths;

    // Copy dependency files, like SDL3 DLLs.
    copy_dependencies(*options, cleanBin);

    set_build_options(options, w);

    compiler_begin_intercept(w);

    // Add static defines here. As it starts the build, we can no longer set 
    // Build_Options from this point on.
    add_build_string(tprint("DIST          :: %;", isDist), w);
    add_build_string(tprint("DEBUG_MEMORY  :: %;", memDbg), w);
    add_build_string(tprint("WITH_TESTS    :: %;", withTests), w);
    add_build_string(tprint("CODEGEN_DEBUG :: %;", printCodegenDebug), w);
    add_build_string(tprint("JAILS         :: %;", #exists(JAILS_DIAGNOSTICS_BUILD)), w);

    // Ok, now we can add all the Jai files.
    add_build_file("Source/Main.jai", w);

    hasDoneCodegen := false;

    while true
    {
        msg := compiler_wait_for_message();
        if msg.kind ==
        {
            case .COMPLETE;
                break;
            case .TYPECHECKED;
                handle_typechecked_message(cast(*Message_Typechecked) msg);
            case .PHASE;
                if hasDoneCodegen
                    continue;
                msgPhase := cast(*Message_Phase) msg;
                if msgPhase.phase == .TYPECHECKED_ALL_WE_CAN
                {
                    hasDoneCodegen = true;
                    do_codegen(w, withTests);
                }
        }
    }

    compiler_end_intercept(w);
    log("Compilation complete.");

    #if OS == .WINDOWS
    {
        log("Setting Windows resources...");
        Windows_Resources :: #import "Windows_Resources";
        Windows_Resources.set_icon_by_filename(tprint("%/%.exe", OUTPUT_DIR, EXE_NAME), "Tremble.ico");
    }
}

do_initial_setup :: ()
{
    // Empty for now.
}

copy_dependencies :: (options: *Build_Options, clean: bool)
{
    #if #exists(JAILS_DIAGNOSTICS_BUILD) return;

    CopyToDo :: struct
    {
        src:  string;
        dest: string;
        loc:  Source_Code_Location;
    };

    copies: [..]CopyToDo;
    defer free(copies.data);

    AddCopy :: (src: string, dest: string, loc := #caller_location) #expand
    {
        array_add(*copies, .{
            src = src,
            dest = dest,
            loc = loc
        });
    }

    #if OS == {
        case .WINDOWS; AddCopy("Modules/jai-sdl3/windows/bin/x64/SDL3.dll", "SDL3.dll");
                       AddCopy("Modules/JaiSteamworks/bin/windows/steam_api64.dll", "steam_api64.dll");

        case .LINUX;   AddCopy("Modules/jai-sdl3/linux/bin/x64/libSDL3.so", "libSDL3.so.0");
                       AddCopy("Modules/JaiSteamworks/bin/linux/libsteam_api.so", "libsteam_api.so");

        case .MACOS;   AddCopy("Modules/jai-sdl3/macos/bin/arm64/libSDL3.0_dynamic.dylib", "libSDL3.0.dylib");
                       AddCopy("Modules/JaiSteamworks/bin/osx/libsteam_api.dylib", "libsteam_api.dylib");
    }

    AddCopy("steam_appid.txt", "steam_appid.txt");

    for copies
    {
        resolved_dest := tprint("%/%", options.output_path, it.dest);
        if clean || !file_exists(resolved_dest)
        {
            dir := path_strip_filename(resolved_dest);
            make_directory_if_it_does_not_exist(dir);

            if (!copy_file(it.src, resolved_dest))
            {
                compiler_report(
                    tprint("Could not copy file from '%' to '%' (Resolved to '%').", it.src, it.dest, resolved_dest),
                    mode=.ERROR_CONTINUABLE,
                    loc=it.loc);
            }
        }
    }
}

load_asset_cook_times :: () -> Table(u64, s64)
{
    cookTimes: Table(u64, s64);

    file, success := file_open("Build/AssetCookTimes.bin");
    if !success
        return cookTimes;
    
    defer file_close(*file);

    magic: u32;
    success = file_read(file, cast(*u8) *magic, size_of(u32));
    if !success || magic != COOK_TIMES_MAGIC
    {
        log_error("Failed to read magic number from AssetCookTimes.bin, or magic number is invalid.");
        return cookTimes;
    }

    numEntries: s32;
    success = file_read(file, cast(*u8) *numEntries, size_of(s32));
    if !success
    {
        log_error("Failed to read number of entries from AssetCookTimes.bin");
        return cookTimes;
    }

    for 0 .. numEntries - 1
    {
        pathHash: u64;
        cookTime: s64;

        success=, tr := file_read(file, cast(*u8) *pathHash, size_of(u64));
        if !success || tr != size_of(u64)
        {
            log_error("Failed to read path hash for entry % from AssetCookTimes.bin", it);
            return cookTimes;
        }

        success, tr = file_read(file, cast(*u8) *cookTime, size_of(s64));
        if !success || tr != size_of(s64)
        {
            log_error("Failed to read cook time for entry % from AssetCookTimes.bin", it);
            return cookTimes;
        }

        table_add(*cookTimes, pathHash, cookTime);
    }

    return cookTimes;
}

write_asset_cook_times :: (cookTimes: *Table(u64, s64))
{
    file, success := file_open("Build/AssetCookTimes.bin", for_writing = true);
    if !success
    {
        log_error("Failed to open AssetCookTimes.bin for writing");
        return;
    }

    defer file_close(*file);

    magic := COOK_TIMES_MAGIC;
    success = file_write(*file, cast(*u8) *magic, size_of(u32));
    if !success
    {
        log_error("Failed to write magic number to AssetCookTimes.bin");
        return;
    }

    numEntries: s32 = xx cookTimes.count;
    success = file_write(*file, cast(*u8) *numEntries, size_of(s32));
    if !success
    {
        log_error("Failed to write number of entries to AssetCookTimes.bin");
        return;
    }

    for cookTimes
    {
        success = file_write(*file, cast(*u8) *it_index, size_of(u64));
        if !success
        {
            log_error("Failed to write path hash for entry % to AssetCookTimes.bin", it_index);
            return;
        }

        success = file_write(*file, cast(*u8) *it, size_of(s64));
        if !success
        {
            log_error("Failed to write cook time for entry % to AssetCookTimes.bin", it_index);
            return;
        }
    }
}

cook_assets :: (clean: bool)
{
    begin := current_time_monotonic();
    print_color("Cooking assets...\n", color = Console_Color.WHITE);

    cookTimes: Table(u64, s64) = ifx clean then .{} else load_asset_cook_times();
    defer table_reset(*cookTimes);

    make_directory_if_it_does_not_exist(COOKED_CONTENT_DIR);

    Data :: struct
    {
        assetCookers: Table(string, *Asset_Cooker_Info);
        cookInfo: Asset_Cook_Info;
        cookTimes: *Table(u64, s64);
    }
    data: Data = .{ get_asset_cookers(), .{}, *cookTimes };

    for data.assetCookers
    {
        if !it.initialized && it.create != null
        {
            it.state = it.create();
            it.initialized = true;
        }
    }

    defer
    {
        for data.assetCookers
            if it.initialized && it.free != null
                it.free(it.state);
        table_reset(*data.assetCookers);
    }

    visit_files("Content", true, *data, (info: *File_Visit_Info, data: *Data) {
        assetBegin := current_time_monotonic();
 
        ext := path_extension(info.full_name);
        if array_find(IGNORE_EXTENSIONS, ext)
            return;

        print_color("Processing '%'... ", info.full_name, color = Console_Color.WHITE);

        hash := native_XXH32(info.full_name.data, xx info.full_name.count, 123);
        modTimeSecs := to_seconds(info.modification_time);
        found, cookTime := table_find(data.cookTimes, hash);
        if found && cookTime == modTimeSecs
        {
            // This asset has already been cooked and hasn't changed since the last cook, so we can skip it.
            print_color("skipped\n", color = Console_Color.YELLOW);
            return;
        }

        _, _, relativePath := split_from_left(info.full_name, #char "/");
        outPath := tprint("%/%", COOKED_CONTENT_DIR, relativePath);
        outPath = path_strip_extension(outPath);
        make_directory_if_it_does_not_exist(path_strip_filename(outPath));

        success := true;
        found=, processor := table_find(*data.assetCookers, ext);
        if found
        {
            data.cookInfo.inPath  = info.full_name;
            data.cookInfo.outPath = outPath;
            data.cookInfo.meta    = .{};
            data.cookInfo.hasMeta = false;

            if processor.metaMode != .NONE
            {
                metaPath := tprint("%.%", info.full_name, "meta");
                if file_exists(metaPath)
                {
                    success=, meta := json_parse_file(metaPath);
                    if !success
                        array_add(*data.cookInfo.errors, tprint("Failed to parse JSON meta file '%'", metaPath));
                    else
                    {
                        data.cookInfo.hasMeta = true;
                        data.cookInfo.meta = meta;
                    }
                }
                else if processor.metaMode == .REQUIRED
                {
                    array_add(*data.cookInfo.errors, tprint("Meta file '%' is required but not found.", metaPath));
                    success = false;
                }
            }
            
            if success
                success = processor.cooker(processor.state, *data.cookInfo);
        }
        else
        {
            // If it's anything else, then just copy it to the output directory.
            if !copy_file(info.full_name, outPath, true)
            {
                success = false;
                array_add(*data.cookInfo.errors, tprint("Failed to copy file from '%' to '%'", info.full_name, outPath));
            }
        }

        assetEnd := current_time_monotonic();
        if success
        {
            print_color("done in %ms", to_milliseconds(assetEnd - assetBegin), color = Console_Color.GREEN);
            print_color(".\n", color = Console_Color.WHITE);
            table_add(data.cookTimes, hash, modTimeSecs);
        }
        else
        {
            print_color("failed in %ms", to_milliseconds(assetEnd - assetBegin), color = Console_Color.RED);
            print_color(".\n", color = Console_Color.WHITE);
        }

        for data.cookInfo.warnings
            print_color("Warning: %\n", it, color = Console_Color.YELLOW);
        for data.cookInfo.errors
            print_color("Error: %\n", it, color = Console_Color.RED);

        array_reset_keeping_memory(*data.cookInfo.warnings);
        array_reset_keeping_memory(*data.cookInfo.errors);
    });

    write_asset_cook_times(*cookTimes);
    
    end := current_time_monotonic();
    print_color("Asset cooking took ", color = Console_Color.WHITE);
    print_color("%ms", to_milliseconds(end - begin), color = Console_Color.GREEN);
    print_color(".\n\n", color = Console_Color.WHITE);
}

has_note :: (notes: []*Code_Note, note: string) -> bool
{
    for notes
    {
        if it.text == note
            return true;
    }
    return false;
}

handle_typechecked_message :: (msg: *Message_Typechecked)
{
    for msg.structs
    {
        assert(it.expression.kind == .STRUCT);
        code_struct := cast(*Code_Struct)it.expression;

        if array_find(code_struct.defined_type.notes, "Entity")
        {
            if printCodegenDebug
                log("Found entity type: %", code_struct.defined_type.name);
            array_add(*codegenInfo.entityTypes, code_struct);
        }
        else if array_find(code_struct.defined_type.notes, "Asset")
        {
            if printCodegenDebug
                log("Found asset type: %", code_struct.defined_type.name);
            array_add(*codegenInfo.assetTypes, code_struct);
        }
    }

    for msg.declarations
    {
        decl := cast(*Code_Declaration) it.expression;
        if decl.type && decl.type.type == .STRUCT
        {
            s := cast(*Type_Info_Struct) decl.type;
            if s.name != "Log_Section"
                continue;
            array_add(*codegenInfo.logSections, decl);
        }
    }

    for msg.procedure_headers
    {
        assert(it.expression.kind == .PROCEDURE_HEADER);
        code_proc := cast(*Code_Procedure_Header)it.expression;

        if has_note(code_proc.notes, "AssetLoader")
        {
            if printCodegenDebug
                log("Found asset loader: %", code_proc.name);
            array_add(*codegenInfo.assetLoaders, code_proc);
        }
        else if has_note(code_proc.notes, "Test")
        {
            if printCodegenDebug
                log("Found test: %", code_proc.name);
            array_add(*codegenInfo.tests, code_proc);
        }
    }
}

do_codegen :: (w: Workspace, withTests: bool)
{
    log("Starting codegen...");

    typesBuilder: String_Builder;
    defer reset(*typesBuilder);

    append(*typesBuilder, "Entity_Types :: Type.[\n");
    append(*typesBuilder, "    void,\n");
    for codegenInfo.entityTypes
        append(*typesBuilder, tprint("    %, \n", it.defined_type.name));
    append(*typesBuilder, "];\n");

    append(*typesBuilder, "Asset_Types :: Type.[\n");
    for codegenInfo.assetTypes
        append(*typesBuilder, tprint("    %, \n", it.defined_type.name));
    append(*typesBuilder, "];\n");

    append(*typesBuilder, "\nAsset_Loaders :: Asset_Loader.[\n");
    for codegenInfo.assetLoaders
        append(*typesBuilder, tprint("    %,\n", it.name));
    append(*typesBuilder, "];\n");

    if withTests
    {
        append(*typesBuilder, "\nTests :: Test_Info.[\n");
        for codegenInfo.tests
            append(*typesBuilder, tprint("    {name = \"%\", test = %},\n", it.name, it.name));
        append(*typesBuilder, "];\n");
    }

    append(*typesBuilder, "\nLog_Sections :: *Log_Section.[\n");
    for codegenInfo.logSections
        append(*typesBuilder, tprint("    *%, \n", it.name));
    append(*typesBuilder, "];\n");

    for codegenInfo.logSections
    {
        TEMPLATE :: #string END
        log_name           :: #bake_arguments tremble_log(section = *theSection);
        log_name_box       :: #bake_arguments tremble_log_box(section = *theSection);
        log_name_error     :: #bake_arguments tremble_log_error(section = *theSection);
        log_name_error_box :: #bake_arguments tremble_log_error_box(section = *theSection);
        END

        _, _, right := split_from_right(it.name, #char "_");
        s := replace(TEMPLATE, "name", to_lower_copy(right));
        s = replace(s, "theSection", it.name);
        add_build_string(s, w);
    }

    str := builder_to_string(*typesBuilder);
    add_build_string(str, w);
    if printCodegenDebug
        log("Generated types code:\n% \n", str);

    log("Codegen complete.");
}

#load "Tools/AssetProcessors/ModelProcessor.jai";
#load "Tools/AssetProcessors/ShaderProcessor.jai";
#load "Tools/AssetProcessors/TextureProcessor.jai";
#load "Tools/AssetProcessors/MaterialProcessor.jai";

#import "Basic";
#import "Compiler";
#import "File_Utilities";
#import "File";
#import "Hash_Table";
#import "jaison";
#import "Print_Color";
#import "slang-jai";
#import "String";
#import "xxHash";
