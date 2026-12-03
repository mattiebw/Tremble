Texture :: struct
{
    id: GLuint;
}

texture_load_from_file :: (path: string, texture: *Texture) -> success: bool
{
    data := read_entire_file(path);
    if !data
        return false;
    defer free(data);
    return texture_load(data, texture);
}

texture_load :: (data: string, texture: *Texture, nearest: bool = true) -> success: bool
{
    width, height, channels: s32;
    image := stbi_load_from_memory(data.data, xx data.count, *width, *height, *channels, 4);
    if !image
    {
        log_core_error("Failed to load texture: %", to_string(stbi_failure_reason()));
        return false;
    }
    defer stbi_image_free(image);

    glGenTextures(1, *texture.id);
    glBindTexture(GL_TEXTURE_2D, texture.id);
    // mware(@todo): Configurable per texture in the meta file.
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_REPEAT);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_REPEAT);
    if nearest
    {
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
    }
    else
    {
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    }
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, xx width, xx height, 0, GL_RGBA, GL_UNSIGNED_BYTE, image);
    glGenerateMipmap(GL_TEXTURE_2D);

    return true;
}

texture_free :: (texture: *Texture)
{
    if texture.id != 0
        glDeleteTextures(1, *texture.id);
}

process_texture :: (loadInfo: *Asset_Load_Info) -> processed: bool, success: bool
{
    if path_extension(loadInfo.inPath) != "ttex"
        return false, false;

    textureAsset: TextureAsset;
    success := texture_load_from_file(loadInfo.inPath, *textureAsset.texture);
    if !success
    {
        log_core_error("Failed to load texture: %", loadInfo.inPath);
        return true, false;
    }
    add_asset_with_path(loadInfo.relPath, *textureAsset);
    // log_core("Loaded texture: %, id: %", loadInfo.relPath, textureAsset.id);

    return true, true;
} @AssetLoader

process_image :: (loadInfo: *Asset_Load_Info) -> processed: bool, success: bool
{
    if path_extension(loadInfo.inPath) != "timg"
        return false, false;

    imageAsset: ImageAsset;
    imageAsset.data.data = stbi_load(to_c_string(loadInfo.inPath,, temp), *imageAsset.width, *imageAsset.height, *imageAsset.channels, 0);
    if (!imageAsset.data.data)
    {
        log_core_error("Failed to load image: %", loadInfo.inPath);
        return true, false;
    }

    imageAsset.data.count = imageAsset.width * imageAsset.height * imageAsset.channels;
    // log_core("Loaded image: % (width: %, height: %, channels: %, size: % bytes)", loadInfo.relPath, imageAsset.width, imageAsset.height, imageAsset.channels, imageAsset.data.count);

    add_asset_with_path(loadInfo.relPath, *imageAsset);

    return true, true;
} @AssetLoader

#scope_file

using gl;

#import "File";
#import "GL"(ENABLE_ALL_EXTENSIONS = true);
