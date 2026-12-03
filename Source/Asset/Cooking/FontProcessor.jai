MSDF_File :: struct
{
    magic: u32 = 0x4653444D; // "MSDF"
    numGlyphs: u32;
    info: MSDF_Info;
}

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

serialise_font_file :: (builder: *String_Builder, file: *MSDF_File)
{
    append(builder, xx *file.magic,        size_of(u32));
    append(builder, xx *file.numGlyphs,    size_of(u32));
    append(builder, xx *file.info.atlas,   size_of(MSDF_Atlas));
    append(builder, xx *file.info.metrics, size_of(MSDF_Metrics));

    for *file.info.glyphs
        append(builder, xx it, size_of(MSDF_Glyph));
}

deserialise_font_file :: (data: *string, info: *MSDF_Info) -> success: bool, error: string
{
    magic := ReadFromStr(data, u32);
    if data.count < size_of(u32)
        return false, "Font file is too small to contain magic number.";
    if magic.* != 0x4653444D
        return false, tprint("Invalid font file magic number: wanted %, found %", 0x4653444D, magic.*);

    if data.count < size_of(u32)
        return false, "Font file is too small to contain number of glyphs.";
    numGlyphs := ReadFromStr(data, u32);
    array_resize(*info.glyphs, numGlyphs.*);

    if data.count < size_of(MSDF_Atlas)
        return false, "Font file is too small to contain MSDF_Atlas.";
    info.atlas = ReadFromStr(data, MSDF_Atlas).*;

    if data.count < size_of(MSDF_Metrics)
        return false, "Font file is too small to contain MSDF_Metrics.";
    info.metrics = ReadFromStr(data, MSDF_Metrics).*;

    for 0..numGlyphs.* - 1
    {
        if data.count < size_of(MSDF_Glyph)
            return false, tprint("Font file is too small to contain MSDF_Glyph %.", it);
        info.glyphs[it] = ReadFromStr(data, MSDF_Glyph).*;
    }

    return true, "";
}

FONT_EXTENSION :: "tfnt";

#scope_file

#import "Basic";
#import "Process";
#import "jaison";
