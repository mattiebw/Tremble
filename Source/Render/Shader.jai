slang_stage_to_gl_stage :: (stage: SlangStage) -> glStage: u32
{
    if stage ==
    {
        case .VERTEX;
            return GL_VERTEX_SHADER;
        case .FRAGMENT;
            return GL_FRAGMENT_SHADER;
        case .COMPUTE;
            return GL_COMPUTE_SHADER;
        case .GEOMETRY;
            return GL_GEOMETRY_SHADER;
        case;
            log_render_error("Unknown or unsupported Slang stage: %", stage);
            return GL_INVALID_ENUM;
    }
}

shader_load_from_path :: (path: string) -> success: bool, shader: Shader
{
    success, shaderFile := parse_shader_file(path);
    if !success // No need to log as parse_shader_file should do that.
        return false, .{};
    defer free_shader_file(*shaderFile);

    success=, shader := shader_load(*shaderFile);
    return success, shader;
}

shader_load :: (shaderFile: *Shader_File) -> success: bool, shader: Shader 
{
    shader: Shader;

    // A temporary array, used to check for duplicate stages in the shader file.
    addedStages: [..]SlangStage;
    addedStages.allocator = temp;
    array_reserve(*addedStages, shaderFile.stages.count);

    defer for *shaderFile.stages
    {
        if it.shaderId != 0 
            glDeleteShader(it.shaderId);
    }

    for *shaderFile.stages
    {
        if array_find(addedStages, it.stage)
        {
            log_render_error("Shader file has duplicate stage: %", it.stage);
            return false, shader;
        }

        array_add(*addedStages, it.stage);

        glStage := slang_stage_to_gl_stage(it.stage);
        if glStage == GL_INVALID_ENUM
        {
            log_render_error("Shader file has unknown or unsupported stage: %", it.stage);
            return false, shader;
        }

        it.shaderId = glCreateShader(glStage);
        if it.shaderId == 0
        {
            log_render_error("Failed to create OpenGL shader for stage: %", it.stage);
            return false, shader;
        }

        // Clear the OpenGL error state before calling glShaderBinary, as it can set an error if the binary format is not supported.
        while glGetError() != GL_NO_ERROR {}

        if shaderFile.isSpirV
        {
            glShaderBinary(1, *it.shaderId, GL_SHADER_BINARY_FORMAT_SPIR_V, it.data.data, xx it.data.count);
            glSpecializeShader(it.shaderId, temp_c_string(it.entryPoint), 0, null, null);
        }
        else
        {
            size: GLint = xx it.data.count;
            glShaderSource(it.shaderId, 1, *it.data.data, *size);
            glCompileShader(it.shaderId);
        }

        error := glGetError();
        if error != GL_NO_ERROR
        {
            log_render_error("Failed to load shader stage %: OpenGL error code %", it.stage, error);
            return false, shader;
        }

        compiled: s32;
        glGetShaderiv(it.shaderId, GL_COMPILE_STATUS, *compiled);
        if compiled == xx GL_FALSE
        {
            // Ok, compilation failed. Get the error.
            len: s32;
            glGetShaderiv(it.shaderId, GL_INFO_LOG_LENGTH, *len);

            err := talloc_string(len);
            actualLen: u32;
            glGetShaderInfoLog(it.shaderId, xx len, *actualLen, err.data);
            err.count = xx actualLen;
            
            log_render_error("Failed to compile shader stage %", it.stage);
            log_render_error("Shader compilation error: %", err);
            return false, shader;
        }
    }

    shader.programId = glCreateProgram();
    if shader.programId == 0
    {
        log_render_error("Failed to create OpenGL shader program.");
        return false, shader;
    }

    for *shaderFile.stages
    {
        log_render("Attaching shader stage % to program %", it.stage, shader.programId);
        glAttachShader(shader.programId, it.shaderId);
    }

    log_render("Linking shader program %", shader.programId);
    glLinkProgram(shader.programId);

    linked: s32;
    glGetProgramiv(shader.programId, GL_LINK_STATUS, *linked);
    if linked == xx GL_FALSE
    {
        // Ok, linking failed. Get the error.
        len: s32;
        glGetProgramiv(shader.programId, GL_INFO_LOG_LENGTH, *len);

        err := talloc_string(len);
        actualLen: u32;
        glGetProgramInfoLog(shader.programId, xx len, *actualLen, err.data);
        err.count = xx actualLen;

        glDeleteProgram(shader.programId);

        log_render_error("Failed to link shader program.");
        log_render_error("Shader linking error: %", err);
        return false, shader;
    }

    for *shaderFile.stages
        glDetachShader(shader.programId, it.shaderId);

    return true, shader;
}

shader_free :: (shader: *Shader)
{
    if shader.programId != 0
        glDeleteProgram(shader.programId);
}

#scope_file

using gl;

#import "Basic";
#import "GL"(ENABLE_ALL_EXTENSIONS = true);
#import "Utility";
