Texture :: struct
{
    id: GLuint;
    handle: GLuint64;
}

texture_load :: (path: string, texture: *Texture) -> success: bool
{
    width, height, channels: s32;
    image := stbi_load(to_c_string(path,, temp), *width, *height, *channels, 4);
    if !image
    {
        log_core_error("Failed to load texture '%': %", path, stbi_failure_reason());
        return false;
    }
    defer stbi_image_free(image);

    glGenTextures(1, *texture.id);
    glBindTexture(GL_TEXTURE_2D, texture.id);
    // mware(@todo): Configurable per texture in the meta file.
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_REPEAT);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_REPEAT);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, xx width, xx height, 0, GL_RGBA, GL_UNSIGNED_BYTE, image);
    glGenerateMipmap(GL_TEXTURE_2D);

    texture.handle = glGetTextureHandleARB(texture.id);
    glMakeTextureHandleResidentARB(texture.handle);
    
    return true;
}

texture_free :: (texture: *Texture)
{
    if texture.id != 0
        glDeleteTextures(1, *texture.id);
}

#scope_file

using gl;

#import "File";
#import "GL"(ENABLE_ALL_EXTENSIONS = true);
