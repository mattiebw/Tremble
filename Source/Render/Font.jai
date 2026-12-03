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
    Glyph :: struct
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

    msdf:  MSDF_Info;
    atlas: Asset_Ref(TextureAsset);
}

Text_Vertex :: struct
{
    position: Vector3;
    color:    Vector4;
    uv:       Vector2;
}

unload_font_asset :: (font: *FontAsset)
{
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
    success = texture_load(fileData, *atlas.texture);
    if !success
    {
        log_core_error("Failed to load font atlas texture: %", loadInfo.inPath);
        return true, false;
    }

    add_asset_with_path(tprint("%/Atlas", loadInfo.relPath), *atlas);
    font.atlas.id = atlas.id;

    add_asset_with_path(loadInfo.relPath, *font);

    return true, true;
} @AssetLoader
