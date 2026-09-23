//
// Tremble.
//
// Make sure you've cloned the repository recursively, we use GitHub submodules for dependencies.
//
// If it's your first time building, pass -setup, like so:
//     jai Tremble.jai - -setup
// This will do some required setup.
// 

#run build();

build :: ()
{
    set_build_options_dc(.{do_output = false});
    rootOptions := get_build_options();

    if array_find(rootOptions.compile_time_command_line, "-setup")
        do_initial_setup();

    shouldGenerateTrenchbroom := array_find(rootOptions.compile_time_command_line, "-gen_tb");

    w := compiler_create_workspace("Tremble");

    options := get_build_options(w);
    copy_commonly_propagated_fields(get_build_options(), *options);
    #if #exists(JAILS_DIAGNOSTICS_BUILD) options.output_type = .NO_OUTPUT;
    #if #exists(JAILS_DIAGNOSTICS_BUILD) options.write_added_strings = false;
    options.output_executable_name = "Tremble";
    options.intermediate_path = "Build/Intermediates";
    options.output_path = "Build";

    isDist := array_find(rootOptions.compile_time_command_line, "-dist");
    memDbg := array_find(rootOptions.compile_time_command_line, "-memdbg");

    if array_find(rootOptions.compile_time_command_line, "-process_models")
    {
        assimp_test();
    }
    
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
    copy_dependencies(*options);

    set_build_options(options, w);

    compiler_begin_intercept(w);

    // Add static defines here. As it starts the build, we can no longer set 
    // Build_Options from this point on.
    add_build_string(tprint("DIST :: %;", isDist), w);
    add_build_string(tprint("DEBUG_MEMORY :: %;", memDbg), w);

    // Ok, now we can add all the Jai files.
    files := find_all_files(tprint("%/Source", #filepath), "jai", .[]);
    defer free(files.data);
    for files
        add_build_file(it, w);

    while true
    {
        msg := compiler_wait_for_message();
        if msg.kind ==
        {
            case .COMPLETE;
                break;
        }
    }

    log("Compilation complete.");
}

do_initial_setup :: ()
{
    // Empty for now.
}

copy_dependencies :: (options: *Build_Options)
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

    // TODO(mware): Add VMA copies for linux and macos.
    #if OS == {
        case .WINDOWS; AddCopy("Modules/jai-sdl3/windows/bin/x64/SDL3.dll", "SDL3.dll");

        case .LINUX;   AddCopy("Modules/jai-sdl3/linux/bin/x64/libSDL3.so", "libSDL3.so.0");

        case .MACOS;   AddCopy("Modules/jai-sdl3/macos/bin/arm64/libSDL3.0_dynamic.dylib", "libSDL3.0.dylib");
    }

    for copies
    {
        resolved_dest := tprint("%/%", options.output_path, it.dest);
        if !file_exists(resolved_dest)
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

// Returns an array of all files under root of the given extension (don't include the dot), 
// excluding files under exclude (which are checked via the file's full_name). 
// The output array is dynamically allocated, and the caller is responsible for freeing it.
find_all_files :: (root: string, extension: string, exclude: []string) -> [..]string
{
    Data :: struct
    {
        exclude: []string;
        extension: string;
        output: [..]string;
    }

    trimmedRoot := trim(root, "/\\");
    data := Data.{exclude=exclude, extension=extension};

    visit_files(trimmedRoot, true, *data, (info: *File_Visit_Info, data: *Data) {
        ext, found := path_extension(info.full_name);
        if found && ext == data.extension && !array_find(data.exclude, info.full_name)
        {
            array_add(*data.output, info.full_name);
        }
    });

    return data.output;
}

#load "Tools/ModelProcessor.jai";

#import "Basic";
#import "Compiler";
#import "File";
#import "File_Utilities";
#import "Process";
#import "String";
