SHADER_FILE_MAGIC: u32 : 0x54534852; // "TSHR", Tremble Shader

Shader_File :: struct
{    
    Header :: struct
    {
        magic: u32;
        stageCount: s64;
        dataSize: s64;
    }

    Stage :: struct
    {
        stage: SlangStage;
        entryPoint: string;

        // Data that will be used for the OpenGL loading
        shaderId: u32;
    }

    // When loading a shader, we load the entire file into memory, and then point to the data for each stage. 
    // This is so we can free the memory when we're done with the shader.
    dataPtr: *u8;

    magic: u32 = SHADER_FILE_MAGIC;
    stages: [..]Stage;
    data: []u8;
}

Shader :: struct
{
    programId: u32;
}

parse_shader_file :: (path: string) -> success: bool, shaderFile: Shader_File
{
    shaderFile: Shader_File;
    data, success := read_entire_file(path);
    if !success
    {
        log_error("Failed to read shader file '%'.", path);
        return false, shaderFile;
    }

    shaderFile.dataPtr = data.data;

    if data.count < size_of(Shader_File.Header)
    {
        free(data);
        log_error("Shader file '%' is invalid; not enough data for header.", path);
        return false, shaderFile;
    }
    header := ReadFromStr(*data, Shader_File.Header);

    if header.magic != SHADER_FILE_MAGIC
    {
        free(data);
        log_error("Shader file '%' has invalid magic number: % (expected %)", path, header.magic, SHADER_FILE_MAGIC);
        return false, shaderFile;
    }
    shaderFile.magic = header.magic;

    array_resize(*shaderFile.stages, header.stageCount);

    for *shaderFile.stages
    {
        if data.count < size_of(SlangStage) + size_of(s64)
        {
            free(data);
            log_error("Shader file '%' is invalid; not enough data for stage %'s header.", path, it_index);
            return false, shaderFile;
        }
        it.stage = ReadFromStr(*data, SlangStage).*;

        entryPointLength := ReadFromStr(*data, s64).*;
        if data.count < entryPointLength
        {
            free(data);
            log_error("Shader file '%' is invalid; not enough data for stage %'s entry point - expected % bytes, got %.", path, it_index, entryPointLength, data.count);
            return false, shaderFile;
        }
        it.entryPoint = string.{
            data = data.data,
            count = entryPointLength
        };
        data.data += entryPointLength;
        data.count -= entryPointLength;
    }

    if header.dataSize != data.count
    {
        free(data);
        log_error("Shader file '%' is invalid; mismatched SPIR-V data size - expected % bytes, got %.", path, header.dataSize, data.count);
        return false, shaderFile;
    }

    shaderFile.data = .{
        data = data.data,
        count = header.dataSize
    };

    return true, shaderFile;
}

write_shader_file :: (path: string, shader_file: Shader_File) -> success: bool
{
    file, success := file_open(path, for_writing = true);
    if !success
    {
        log_error("Failed to open shader file '%' for writing.", path);
        return false;
    }
    defer file_close(*file);

    header := Shader_File.Header.{
        magic = shader_file.magic,
        stageCount = xx shader_file.stages.count,
        dataSize = xx shader_file.data.count
    };
    success &= file_write(*file, cast(*u8) *header, size_of(Shader_File.Header));

    for shader_file.stages
    {
        success &= file_write(*file, cast(*u8) *it.stage, size_of(SlangStage));
        success &= write_length_prefixed_string_to_file(*file, it.entryPoint);
    }

    success &= file_write(*file, cast(*u8) shader_file.data.data, shader_file.data.count);

    if !success
    {
        log_error("Failed to write shader file '%'.", path);
        return false;
    }

    return success;
}

free_shader_file :: (shaderFile: *Shader_File)
{
    array_free(shaderFile.stages);

    if shaderFile.dataPtr != null
        free(shaderFile.dataPtr);
    else
        array_free(shaderFile.data);
}

#scope_file

#import "Basic";
#import "File";
#import "slang-jai";
#import "Utility";
