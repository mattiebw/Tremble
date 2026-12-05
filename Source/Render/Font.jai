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
