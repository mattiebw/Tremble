#if !DIST
{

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
    metaMode  = .OPTIONAL,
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

ASSET_COOKER_MAP: Asset_Cooker_Info : .{
    create    = null,
    free      = null,
    cooker    = map_processor_cook,
    state     = null,
    metaMode  = .NONE,
};

ASSET_COOKER_FONT: Asset_Cooker_Info : .{
    create    = null,
    free      = null,
    cooker    = font_processor_cook,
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
    table_add(*table, "obj",   *ASSET_COOKER_MODEL);

    table_add(*table, "mat",   *ASSET_COOKER_MATERIAL);

    table_add(*table, "map",   *ASSET_COOKER_MAP);

    table_add(*table, "ttf",   *ASSET_COOKER_FONT);

    return table;
};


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

cook_assets :: (rawDir: string, outDir: string, cleanCook: bool)
{
    if cleanCook
    {
        print_color("Cleaning cooked assets...\n", color = Console_Color.WHITE);
        delete_directory(outDir);
        file_delete(COOK_TIMES_FILE);
    }

    begin := current_time_monotonic();
    print_color("Cooking assets...\n", color = Console_Color.WHITE);

    cookTimes: Table(u64, s64) = ifx cleanCook then .{} else load_asset_cook_times();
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

#run
{
    if SHOULD_COOK && !JAILS cook_assets(CONTENT_DIR, COOKED_CONTENT_DIR, CLEAN_COOK);
}

COOK_TIMES_MAGIC   :: 0x54414354; // "TACT", Tremble Asset Cook Times
COOK_TIMES_FILE    :: "Build/AssetCookTimes.bin";
CONTENT_DIR        :: "Content";
COOKED_CONTENT_DIR :: "Build/Content";
TEMP_DIR           :: "Temp";
IGNORE_EXTENSIONS  :: string.["meta"];

#scope_file

#import "Basic";
#import "Print_Color";

#load "MapProcessor.jai";
#load "MaterialProcessor.jai";
#load "ModelProcessor.jai";
#load "ShaderProcessor.jai";
#load "TextureProcessor.jai";
#load "FontProcessor.jai";

}
