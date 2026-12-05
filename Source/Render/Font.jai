MSDF_Atlas :: struct
{
    size: u32;
    width: u32;
    height: u32;
    yOrigin: string;
}

MSDF_Metrics :: struct
{
    emSize: float32;
    lineHeight: float32;
    ascender: float32;
    descender: float32;
    underlineY: float32;
    underlineThickness: float32;
}

MSDF_Glyph :: struct
{
    unicode: u32;
    advance: float32;
    planeBounds: struct
    {
        left: float32;
        bottom: float32;
        right: float32;
        top: float32;
    }
    atlasBounds: struct
    {
        left: float32;
        bottom: float32;
        right: float32;
        top: float32;
    }
}

MSDF_Info :: struct
{
    atlas: MSDF_Atlas;
    metrics: MSDF_Metrics;
    glyphs: [..]MSDF_Glyph;
}

MSDF_File :: struct
{
    magic: u32 = 0x4653444D; // "MSDF"
    numGlyphs: u32;
    info: MSDF_Info;
}

FontAsset :: struct @Asset
{
    using #as asset: Asset;

    msdf:         MSDF_Info;
    characterMap: Table(u8, *MSDF_Glyph);
    atlas:        Asset_Ref(TextureAsset);
}

Text_Vertex :: struct
{
    position: Vector3;
    color:    Vector4;
    uv:       Vector2;
}

FONT_EXTENSION :: "tfnt";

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

unload_font_asset :: (font: *FontAsset)
{
    table_reset(*font.characterMap);
    array_free(font.msdf.glyphs);
}

process_font :: (loadInfo: *Asset_Load_Info) -> processed: bool, success: bool
{
    if path_extension(loadInfo.inPath) != "tfnt"
        return false, false;

    fileData := read_entire_file(loadInfo.inPath);
    if !fileData
    {
        log_core_error("Failed to read font file: %", loadInfo.inPath);
        return true, false;
    }
    origData := fileData;
    defer free(origData);

    font: FontAsset;
    success := deserialise_font_file(*fileData, *font.msdf);
    if !success
        return true, false;

    atlas: TextureAsset;
    success = texture_load(fileData, *atlas.texture, false);
    if !success
    {
        log_core_error("Failed to load font atlas texture: %", loadInfo.inPath);
        return true, false;
    }

    // Build the character map for quick lookup of glyphs by character code.
    // We only support ASCII characters for now, but this can be expanded in the future.
    for *font.msdf.glyphs
        table_add(*font.characterMap, xx it.unicode, it);

    texName := tprint("%/Atlas", loadInfo.relPath);
    add_asset_with_path(texName, *atlas);
    font.atlas.id = HashAssetPath(texName);

    add_asset_with_path(loadInfo.relPath, *font);

    return true, true;
} @AssetLoader

// mware(@todo): Incomplete
measure_string :: (font: *FontAsset, text: string) -> width: float32, height: float32
{
    width  := 0.0;
    height := font.msdf.metrics.lineHeight;
    fsScale := 1.0 / (font.msdf.metrics.ascender - font.msdf.metrics.descender);

    for text
    {
        found, glyph := table_find(*font.characterMap, xx it);
        if !found
            continue;

        width += glyph.advance * fsScale;
    }

    return width, height;
}
