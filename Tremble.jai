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

Codegen_Entity_Replicated_Property :: struct
{
    name:      string;
    typeName:  string;
    id:        u32;
    offset:    s32;
    size:      s32;
    canMemcpy: bool;
    interped:  bool;
    ownerAuth: bool;
}

Codegen_Entity :: struct
{
    entityType:      *Code_Struct;
    replicatedProps: [..]Codegen_Entity_Replicated_Property;
}

isDist := false;
printCodegenDebug := false;
codegenInfo: struct
{
    entityTypes:  [..]Codegen_Entity;
    assetTypes:   [..]Code_Struct;
    packetTypes:  [..]Code_Struct;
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

    genTB             :=  array_find(rootOptions.compile_time_command_line, "-gen_tb");
    isDist             =  array_find(rootOptions.compile_time_command_line, "-dist");
    memDbg            :=  array_find(rootOptions.compile_time_command_line, "-memdbg");
    cleanCook         :=  array_find(rootOptions.compile_time_command_line, "-clean_cook");
    cleanBin          :=  array_find(rootOptions.compile_time_command_line, "-clean_bin");
    shouldCook        := !array_find(rootOptions.compile_time_command_line, "-skip_cook");
    printCodegenDebug  =  array_find(rootOptions.compile_time_command_line, "-codegendbg");

    if array_find(rootOptions.compile_time_command_line, "-clean")
    {
        cleanCook = true;
        cleanBin = true;
    }

    #if #exists(JAILS_DIAGNOSTICS_BUILD)
        withTests := true;
    else
        withTests := array_find(rootOptions.compile_time_command_line, "-test");
    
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
    add_build_string(tprint("ROOT          :: \"%\";", path_strip_filename(#filepath)), w);

    // Cook related constants.
    add_build_string(tprint("SHOULD_COOK   :: %;", shouldCook), w);
    add_build_string(tprint("CLEAN_COOK    :: %;", cleanCook), w);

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

    AddCopy :: (src: string, dest: string, nonDistOnly: bool = false, loc := #caller_location) #expand
    {
        if nonDistOnly && isDist
            return;
        array_add(*copies, .{
            src = src,
            dest = dest,
            loc = loc
        });
    }

    #if OS == {
        case .WINDOWS; AddCopy("Modules/jai-sdl3/windows/bin/x64/SDL3.dll", "SDL3.dll");
                       AddCopy("Modules/JaiSteamworks/bin/windows/steam_api64.dll", "steam_api64.dll");
                       AddCopy("Modules/jai-box3d/bin/windows/box3d.dll", "box3d.dll");
                       AddCopy("Modules/assimp-jai/windows/assimp-vc143-mt.dll", "assimp-vc143-mt.dll", true);
                       AddCopy("Modules/slang-jai/lib/win/slang-compiler.dll", "slang-compiler.dll", true);

        case .LINUX;   AddCopy("Modules/jai-sdl3/linux/bin/x64/libSDL3.so", "libSDL3.so.0");
                       AddCopy("Modules/JaiSteamworks/bin/linux/libsteam_api.so", "libsteam_api.so");
                       // mware(@todo): box3d!
                       AddCopy("Modules/assimp-jai/linux/libassimp.5.4.3.so", "libassimp.5.4.3.so", true);
                       AddCopy("Modules/slang-jai/lib/linux/libslang.so", "libslang.so", true);
                       AddCopy("Modules/slang-jai/lib/linux/libslang-rt.so", "libslang-rt.so", true);
                       AddCopy("Modules/slang-jai/lib/linux/libgfx.so", "libgfx.so", true);

        case .MACOS;   AddCopy("Modules/jai-sdl3/macos/bin/arm64/libSDL3.0_dynamic.dylib", "libSDL3.0.dylib");
                       AddCopy("Modules/JaiSteamworks/bin/osx/libsteam_api.dylib", "libsteam_api.dylib");
                       // mware(@todo): box3d!
                       AddCopy("Modules/assimp-jai/macos/assimp.dylib", "assimp.dylib", true);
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

has_note :: (notes: []*Code_Note, note: string) -> bool
{
    for notes
    {
        if it.text == note
            return true;
    }
    return false;
}

add_entity_replicated_props :: (structInfo: *Type_Info_Struct, entity: *Codegen_Entity)
{
    for structInfo.members
    {
        if it.type.type == .STRUCT && it.flags & .AS
        {
            add_entity_replicated_props(cast(*Type_Info_Struct)it.type, entity);
        }
        else if array_find(it.notes, "Replicated")
        {
            prop: Codegen_Entity_Replicated_Property;
            prop.name      = it.name;
            typeNameBuilder: String_Builder;
            print_type_to_builder(*typeNameBuilder, it.type);
            prop.typeName  = builder_to_string(*typeNameBuilder);
            prop.id        = xx native_XXH32(it.name.data, xx it.name.count, 0);
            prop.offset    = xx it.offset_in_bytes;
            prop.size      = xx it.type.runtime_size;
            prop.canMemcpy = type_is_valid_for_direct_replication(it.type);

            wantsInterped := array_find(it.notes, "Interp");
            if wantsInterped && !prop.canMemcpy
                compiler_report(tprint("Property % in entity % is marked as Replicated and Interp, but it cannot valid for direct replication. Only properties that can be directly replicated can be interpolated.", prop.name, structInfo.name));
            prop.interped = wantsInterped;

            prop.ownerAuth = array_find(it.notes, "OwnerAuth");

            array_add(*entity.replicatedProps, prop);
        }
    }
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
            entity: Codegen_Entity;
            entity.entityType = code_struct;
            add_entity_replicated_props(cast(*Type_Info_Struct)code_struct.defined_type, *entity);
            array_add(*codegenInfo.entityTypes, entity);
        }
        else if array_find(code_struct.defined_type.notes, "Asset")
        {
            if printCodegenDebug
                log("Found asset type: %", code_struct.defined_type.name);
            array_add(*codegenInfo.assetTypes, code_struct);
        }
        else if array_find(code_struct.defined_type.notes, "Packet")
        {
            if printCodegenDebug
                log("Found packet type: %", code_struct.defined_type.name);
            array_add(*codegenInfo.packetTypes, code_struct);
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
        append(*typesBuilder, tprint("    %, \n", it.entityType.defined_type.name));
    append(*typesBuilder, "];\n");

    for *ent: codegenInfo.entityTypes
    {
        append(*typesBuilder, tprint("%_Replicated_Properties :: Replicated_Property.[\n", ent.entityType.defined_type.name));
        for ent.replicatedProps
        {
            append(*typesBuilder, tprint("    {name = \"%\", type = type_of(%.%), id = %, offset = %, size = %, canMemcpy = %, lerpFunc = %, ownerAuth = %},\n", 
                it.name, ent.entityType.defined_type.name, it.name, it.id, it.offset, it.size, it.canMemcpy, ifx it.interped then tprint("Lerp_Thunk(%).proc", it.typeName) else "null", it.ownerAuth));
        }
        append(*typesBuilder, "];\n");
        append(*typesBuilder, tprint("#assert %_Replicated_Properties.count <= 256 \"There can't be more than 256 replicated properties per entity, as they are indexed by a u8\";\n", ent.entityType.defined_type.name));

        // if hasLerpedProps
        // {
        //     append(*typesBuilder, tprint("%_Lerped_Property_Store :: struct {\n", ent.entityType.defined_type.name));
        //     for ent.replicatedProps
        //     {
        //         if !it.interped
        //             continue;
        //         append(*typesBuilder, tprint("    %: [LERP_STORAGE_SIZE]%;\n", it.name, it.typeName));
        //         append(*typesBuilder, tprint("    %_last: s32;\n", it.name));
        //     }
        //     append(*typesBuilder, "};\n");
        // }
    }

    append(*typesBuilder, "Asset_Types :: Type.[\n");
    for codegenInfo.assetTypes
        append(*typesBuilder, tprint("    %, \n", it.defined_type.name));
    append(*typesBuilder, "];\n");

    append(*typesBuilder, "Packet_Types :: Type.[\n");
    for codegenInfo.packetTypes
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

#import "Basic";
#import "Compiler";
#import "File_Utilities";
#import "File";
#import "Hash_Table";
#import "jaison";
#import "Print_Color";
#import "slang-jai";
#import "String";
#import "Utility";
#import "xxHash";
