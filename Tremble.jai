//
// Tremble.
//
// Make sure you've cloned the repository recursively, we use GitHub submodules for dependencies.
//
// If it's your first time building, pass -setup, like so:
//     jai Tremble.jai - -setup
// This will do some required setup.
// 

SETUP_DIR          :: "Temp";
SLANG_UNZIP_DEST   :: "Bin/Slang";

#if OS ==
{
    case .WINDOWS;
        SLANG_URL      :: "https://github.com/shader-slang/slang/releases/download/v2026.18.2/slang-2026.18.2-windows-x86_64.zip";
        SLANG_BIN_PATH :: #run tprint("%/bin/slangc.exe", SLANG_UNZIP_DEST);
}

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

// Copied from download.jai example from Curl module.
// Curl expects a C function, that's why we have to use #c_call, and since #c_call doesn't provide a context and JAI function need it, we push_context
write_callback :: (contents: *u8, count: u64, size: u64, file: *File) -> u64 #c_call {
    total_size := count * size;
    push_context {
        file_write(file, contents, cast(s64) total_size);
    }

    return total_size;
}

progress_callback :: (clientp: *void, dltotal: s64, dlnow: s64, ultotal: s64, ulnow: s64) -> s32 #c_call {
    if dltotal <= 0 {
        return 0; // total size unknown (e.g. server didn't send Content-Length); nothing sensible to show yet
    }

    percent := cast(float) dlnow / cast(float) dltotal * 100.0;

    push_context {
        lastPercentChars := cast(*s32) clientp;
        for 0 .. lastPercentChars.*
            print("\x08 \x08"); // Erase the last percentage characters
        
        percentStr := tprint("%", formatFloat(percent, trailing_width=1));
        print_color("%\%", percentStr, color = .GREEN);
        lastPercentChars.* = xx percentStr.count;
    }

    return 0; // returning non-zero aborts the transfer
}

do_initial_setup :: ()
{
    curl := curl_easy_init();
    if !curl
    {
        print_color("Failed to set up - could not initialise libcurl.\n", color = Console_Color.RED);
        return;
    }
    
    defer curl_easy_cleanup(curl);

    slangZipPath := tprint("%/slang.zip", SETUP_DIR);

    {
        file, success := file_open(slangZipPath, for_writing = true);
        if !success
        {
            print_color("Failed to set up - could not open file for writing: %\n", tprint("%/slang.zip", SETUP_DIR), color = Console_Color.RED);
            return;
        }

        defer file_close(*file);

        lastPercentChars: s32 = 0;

        curl_easy_setopt(curl, .SSL_OPTIONS, CURLSSLOPT_NATIVE_CA);
        curl_easy_setopt(curl, .URL, SLANG_URL); // No need to convert to a C string, since it's a static string, which are always null-terminated.
        curl_easy_setopt(curl, .FOLLOWLOCATION, 1);
        curl_easy_setopt(curl, .MAXREDIRS, 10);
        curl_easy_setopt(curl, .FAILONERROR, 1);
        curl_easy_setopt(curl, .WRITEFUNCTION, write_callback);
        curl_easy_setopt(curl, .WRITEDATA, *file);
        curl_easy_setopt(curl, .NOPROGRESS, 0);
        curl_easy_setopt(curl, .XFERINFOFUNCTION, progress_callback);
        curl_easy_setopt(curl, .XFERINFODATA, *lastPercentChars);

        start := current_time_monotonic();
        print_color("Downloading Slang compiler from '%'...  ", SLANG_URL, color = Console_Color.WHITE);
        res := curl_easy_perform(curl);
        end := current_time_monotonic();
        for 0 .. lastPercentChars
            print("\x08 \x08"); // Erase the last percentage characters
        if res != 0
        {
            print_color("failed in %ms.\n", to_milliseconds(end - start), color = Console_Color.RED);
            print_color("Error: %\n", to_string(curl_easy_strerror(res)), color = Console_Color.RED);
            return;
        }
        print_color("completed in %ms.\n", to_milliseconds(end - start), color = Console_Color.GREEN);
    }

    start := current_time_monotonic();
    make_directory_if_it_does_not_exist(SLANG_UNZIP_DEST, recursive = true);
    print_color("Unzipping Slang compiler to '%'... ", SLANG_UNZIP_DEST, color = Console_Color.WHITE);
    extractResult := zip_extract(
        temp_c_string(get_absolute_path(slangZipPath)), 
        temp_c_string(get_absolute_path(SLANG_UNZIP_DEST)), 
        null, null);
    end := current_time_monotonic();
    if extractResult != 0
    {
        print_color("failed (%) in %ms.\n", extractResult, to_milliseconds(end - start), color = Console_Color.RED);
        return;
    }
    print_color("completed in %ms.\n", to_milliseconds(end - start), color = Console_Color.GREEN);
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

    visit_files("Content", true, *cookTimes, (info: *File_Visit_Info, cookTimes: *Table(u64, s64)) {
        assetBegin := current_time_monotonic();

        ext := path_extension(info.full_name);

        if array_find(IGNORE_EXTENSIONS, ext)
            return;

        print_color("Processing '%'... ", info.full_name, color = Console_Color.WHITE);

        secs := to_seconds(info.modification_time);

        hash := native_XXH32(info.full_name.data, xx info.full_name.count, 123);
        found, cookTime := table_find(cookTimes, hash);
        if found && cookTime == secs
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

            success, error = cook_shader(info.full_name, outPath);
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
            table_add(cookTimes, hash, secs);
        }
        else
        {
            print_color("failed in %ms", to_milliseconds(assetEnd - assetBegin), color = Console_Color.RED);
            print_color(".\n", color = Console_Color.WHITE);
            print_color("Error: %.\n", error, color = Console_Color.RED);
        }
    });

    write_asset_cook_times(*cookTimes);
    
    end := current_time_monotonic();
    print_color("Asset cooking took ", color = Console_Color.WHITE);
    print_color("%ms", to_milliseconds(end - begin), color = Console_Color.GREEN);
    print_color(".\n\n", color = Console_Color.WHITE);
}

cook_shader :: (inputPath: string, outputPath: string) -> (success: bool, error: string)
{
    outputName := tprint("%/%", SETUP_DIR, path_strip_extension(path_filename(outputPath)));
    spvOutput  := tprint("%.spv", outputName);
    jsonOutput := tprint("%.json", outputName);
    // (temp file will be deleted along with the entire SETUP_DIR directory when the compiler finishes)

    args: [..]string;
    array_add(*args, SLANG_BIN_PATH);
    array_add(*args, "-o");
    array_add(*args, spvOutput);
    array_add(*args, "-reflection-json");
    array_add(*args, jsonOutput);
    array_add(*args, inputPath);

    slangProcess: Process;
    slangCreationResult := create_process(*slangProcess, ..args, capture_and_return_output = true);
    if !slangCreationResult
        return false, "Failed to create slang compiler process.";

    slangResult: Process_Result;
    while true
    {
        slangWaitSuccess, slangResult= := get_process_result(*slangProcess);
        if !slangWaitSuccess
            return false, "Failed to get process result for slang compiler.";
        if slangResult.type != .STILL_RUNNING
            break;
    }

    if slangResult.type != .EXITED || slangResult.exit_code != 0
    {
        OUTPUT_BUFFER_SIZE :: 1024;
        outputBuffer        : [OUTPUT_BUFFER_SIZE] u8;
        errorBuffer         : [OUTPUT_BUFFER_SIZE] u8;

        readSuccess, outputCount, errorCount := read_from_process(*slangProcess, outputBuffer, errorBuffer);

        output := string.{outputCount, outputBuffer.data};
        error  := string.{errorCount,  errorBuffer.data};

        return false, tprint("Slang failed. Error: %", error);
    }

    return true, "";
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
#import "Curl";
#import "File_Utilities";
#import "File";
#import "Hash_Table";
#import "Print_Color";
#import "Process";
#import "String";
#import "xxHash";
#import "zip";
