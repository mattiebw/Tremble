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

MODEL_EXTENSIONS   :: string.["gltf", "glb"];
SHADER_EXTENSIONS  :: string.["slang"];
IGNORE_EXTENSIONS  :: string.["meta"];

MODEL_FORMAT       :: "tmdl";
SHADER_FORMAT      :: "tsh";

errors, warnings: [..]string;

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
    // defer delete_directory(SETUP_DIR);

    if array_find(rootOptions.compile_time_command_line, "-setup")
        do_initial_setup();

    shouldGenerateTrenchbroom := array_find(rootOptions.compile_time_command_line, "-gen_tb");

    w := compiler_create_workspace("Tremble");

    options := get_build_options(w);
    copy_commonly_propagated_fields(get_build_options(), *options);
    #if #exists(JAILS_DIAGNOSTICS_BUILD) options.output_type = .NO_OUTPUT;
    #if #exists(JAILS_DIAGNOSTICS_BUILD) options.write_added_strings = false;

    options.output_executable_name = EXE_NAME;
    options.output_path            = OUTPUT_DIR;
    options.intermediate_path      = INTERMEDIATE_DIR;

    isDist := array_find(rootOptions.compile_time_command_line, "-dist");
    memDbg := array_find(rootOptions.compile_time_command_line, "-memdbg");
    cleanCook := array_find(rootOptions.compile_time_command_line, "-clean_cook");
    cleanBin := array_find(rootOptions.compile_time_command_line, "-clean_bin");
    #if #exists(JAILS_DIAGNOSTICS_BUILD)
        withTests := true;
    else
        withTests := array_find(rootOptions.compile_time_command_line, "-test");
    printCodegenDebug = array_find(rootOptions.compile_time_command_line, "-codegendbg");

    if cleanCook
    {
        print_color("Cleaning cooked assets...\n", color = Console_Color.WHITE);
        delete_directory(COOKED_CONTENT_DIR);
        file_delete("Build/AssetCookTimes.bin");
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
    add_build_string(tprint("DIST :: %;", isDist), w);
    add_build_string(tprint("DEBUG_MEMORY :: %;", memDbg), w);
    add_build_string(tprint("WITH_TESTS :: %;", withTests), w);
    add_build_string(tprint("CODEGEN_DEBUG :: %;", printCodegenDebug), w);
    add_build_string(tprint("JAILS :: %;", #exists(JAILS_DIAGNOSTICS_BUILD)), w);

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

    // Init slang for shaders before we start cooking.
    // This takes like, 50ms btw!
    slangSession: *IGlobalSession;
    slang_createGlobalSession(SLANG_API_VERSION, *slangSession);
    defer ISlangUnknown_release(slangSession);

    Data :: struct
    {
        cookTimes:    *Table(u64, s64);
        slangSession: *IGlobalSession;
    }

    data: Data = .{ *cookTimes, slangSession };

    visit_files("Content", true, *data, (info: *File_Visit_Info, data: *Data) {
        assetBegin := current_time_monotonic();
 
        ext := path_extension(info.full_name);

        if array_find(IGNORE_EXTENSIONS, ext)
            return;

        print_color("Processing '%'... ", info.full_name, color = Console_Color.WHITE);

        modTimeSecs := to_seconds(info.modification_time);

        hash := native_XXH32(info.full_name.data, xx info.full_name.count, 123);
        found, cookTime := table_find(data.cookTimes, hash);
        if found && cookTime == modTimeSecs
        {
            // This asset has already been cooked and hasn't changed since the last cook, so we can skip it.
            print_color("skipped\n", color = Console_Color.YELLOW);
            return;
        }

        success := true;
        error: string;

        _, _, relativePath := split_from_left(info.full_name, #char "/");

        if array_find(MODEL_EXTENSIONS, ext)
        {
            outPath := tprint("%/%", COOKED_CONTENT_DIR, path_ensure_extension(path_strip_extension(relativePath), MODEL_FORMAT));
            make_directory_if_it_does_not_exist(path_strip_filename(outPath));

            model: Model;
            defer free_model(*model);

            success, error = load_model(info.full_name, *model);
            if success
                success, error = export_model(*model, outPath);
        }
        else if array_find(SHADER_EXTENSIONS, ext)
        {
            outPath := tprint("%/%", COOKED_CONTENT_DIR, path_ensure_extension(path_strip_extension(relativePath), SHADER_FORMAT));
            make_directory_if_it_does_not_exist(path_strip_filename(outPath));

            success = cook_shader(data.slangSession, info.full_name, outPath);
        }
        else
        {
            outPath := tprint("%/%", COOKED_CONTENT_DIR, relativePath);
            make_directory_if_it_does_not_exist(path_strip_filename(outPath));

            // If it's anything else, then just copy it to the output directory.
            if !copy_file(info.full_name, outPath, true)
            {
                success = false;
                error = tprint("Failed to copy file from '%' to '%'", info.full_name, outPath);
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

        for warnings
            print_color("Warning: %\n", it, color = Console_Color.YELLOW);
        for errors
            print_color("Error: %\n", it, color = Console_Color.RED);
        if error.count > 0
            print_color("Error: %\n", error, color = Console_Color.RED);

        array_reset_keeping_memory(*warnings);
        array_reset_keeping_memory(*errors);
    });

    write_asset_cook_times(*cookTimes);
    
    end := current_time_monotonic();
    print_color("Asset cooking took ", color = Console_Color.WHITE);
    print_color("%ms", to_milliseconds(end - begin), color = Console_Color.GREEN);
    print_color(".\n\n", color = Console_Color.WHITE);
}

cook_shader :: (slang: *IGlobalSession, inputPath: string, outputPath: string) -> success: bool
{
    shaderFile: Shader_File;

    targetDesc: TargetDesc;
    targetDesc.format  = .SLANG_SPIRV;
    targetDesc.profile = IGlobalSession_findProfile(slang, temp_c_string("glsl_460"));
    
    sessionDesc: SessionDesc;
    sessionDesc.targets         = *targetDesc;
    sessionDesc.targetCount     = 1;

    SHADER_SEARCH_PATH          :: "Content/Shaders";
    searchPath                  := SHADER_SEARCH_PATH;
    sessionDesc.searchPaths     = *searchPath.data; // Static strings are null-terminated.
    sessionDesc.searchPathCount = 1;

    // List of compiler options here:
    // https://docs.shader-slang.org/en/latest/external/slang/docs/user-guide/08-compiling.html#compiler-options
    options: [..]CompilerOptionEntry;
    defer array_free(options);
    array_add(*options, .{ .EmitSpirvDirectly, .{ .Int, 1, 0, null, null } });
    sessionDesc.compilerOptionEntries    = options.data;
    sessionDesc.compilerOptionEntryCount = xx options.count;

    session: *ISession;
    result := IGlobalSession_createSession(slang, *sessionDesc, *session);
    if result < 0
    {
        array_add(*errors, tprint("Failed to create slang session: %", to_string(slang_getLastInternalErrorMessage())));
        return false;
    }

    moduleDiag: *IBlob;
    module := ISession_loadModule(session, to_c_string(inputPath), *moduleDiag);
    if moduleDiag != null
    {
        if module != null
            array_add(*warnings, tprint("Slang emitted diagnostics: %", to_string(ISlangBlob_getBufferPointer(moduleDiag))));
        else
        {
            array_add(*errors, tprint("Failed to load slang module: %", to_string(ISlangBlob_getBufferPointer(moduleDiag))));
            return false;
        }
    }

    components: [..]*IComponentType;
    array_add(*components, module);

    entryCount := IModule_getDefinedEntryPointCount(module);
    for 0 .. entryCount - 1
    {
        entryPoint: *IEntryPoint;
        IModule_getDefinedEntryPoint(module, it, *entryPoint);

        epLayout := IComponentType_getLayout(entryPoint);
        epReflection := spReflection_getEntryPointByIndex(xx epLayout, 0);

        array_add(*shaderFile.stages, .{
            stage = spReflectionEntryPoint_getStage(epReflection),
            entryPoint = to_string(spReflectionEntryPoint_getName(epReflection))
        });

        array_add(*components, entryPoint);
    }

    composedProgram: *IComponentType;
    composeDiag: *IBlob;
    result = ISession_createCompositeComponentType(session, components.data, components.count, *composedProgram, *composeDiag);
    if SLANG_FAILED(result)
    {
        if result >= 0
            array_add(*warnings, tprint("Slang emitted diagnostics: %", to_string(ISlangBlob_getBufferPointer(composeDiag))));
        else
        {
            array_add(*errors, tprint("Failed to compose shader: %", to_string(ISlangBlob_getBufferPointer(composeDiag))));
            return false;
        }
    }

    linkedProgram: *IComponentType;
    linkDiag: *IBlob;
    result = IComponentType_link(composedProgram, *linkedProgram, *linkDiag);
    if SLANG_FAILED(result)
    {
        if result >= 0
            array_add(*warnings, tprint("Slang emitted diagnostics: %", to_string(ISlangBlob_getBufferPointer(linkDiag))));
        else
        {
            array_add(*errors, tprint("Failed to link shader: %", to_string(ISlangBlob_getBufferPointer(linkDiag))));
            return false;
        }
    }

    spirvBlob: *IBlob;
    spirvDiag: *IBlob;
    result = IComponentType_getTargetCode(linkedProgram, 0, *spirvBlob, *spirvDiag);
    if SLANG_FAILED(result)
    {
        if result >= 0
            array_add(*warnings, tprint("Slang emitted diagnostics: %", to_string(ISlangBlob_getBufferPointer(spirvDiag))));
        else
        {
            array_add(*errors, tprint("Failed to get SPIR-V code from shader: %", to_string(ISlangBlob_getBufferPointer(spirvDiag))));
            return false;
        }
    }

    shaderFile.data.data = cast(*u8) ISlangBlob_getBufferPointer(spirvBlob);
    shaderFile.data.count = cast(s64) ISlangBlob_getBufferSize(spirvBlob);

    write_shader_file(outputPath, shaderFile);

    return true;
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
#load "Source/Render/ShaderFile.jai"; // For shader preprocessor.

#import "Basic";
#import "Compiler";
#import "File_Utilities";
#import "File";
#import "Hash_Table";
#import "Print_Color";
#import "slang-jai";
#import "String";
#import "xxHash";
