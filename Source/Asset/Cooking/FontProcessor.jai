font_processor_cook :: (state: *void, info: *Asset_Cook_Info) -> success: bool
{
    builder: String_Builder;

    tempPath := tprint("%%", ROOT, TEMP_DIR);
    result, output, error := run_command(
        tprint("%Tools/msdf-atlas-gen.exe", ROOT),
        "-font",     info.inPath,
        "-imageout", tprint("%/atlas.png", tempPath),
        "-json",     tprint("%/font.json", tempPath),
        capture_and_return_output = true
    );

    if result.exit_code != 0
    {
        log_error("Failed to run msdfgen. Output was: %", error);
        return false;
    }

    msdfFile: MSDF_File;
    success, msdfInfo := json_parse_file(tprint("%/font.json", tempPath), MSDF_Info);
    msdfFile.info = msdfInfo;
    msdfFile.numGlyphs = xx msdfInfo.glyphs.count;

    textureData := read_entire_file(tprint("%/atlas.png", tempPath), log_errors = false);
    if !textureData
    {
        log_error("Failed to read generated font atlas image.");
        return false;
    }

    serialise_font_file(*builder, *msdfFile);
    append(*builder, textureData.data, textureData.count);

    path := path_strip_filename(info.outPath);
    make_directory_if_it_does_not_exist(path, true);
    outWithExtension := path_ensure_extension(info.outPath, FONT_EXTENSION);
    write_entire_file(outWithExtension, *builder);

    return true;
}

#scope_file

#import "Basic";
#import "Process";
#import "jaison";
