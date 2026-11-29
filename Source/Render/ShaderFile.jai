SHADER_FILE_MAGIC: u32 : 0x54534852; // "TSHR", Tremble Shader

Shader_File :: struct
{    
    Header :: struct
    {
        magic: u32;
        isSpirV: bool;
        stageCount: s64;
    }

    Stage :: struct
    {
        stage: SlangStage;
        entryPoint: string;
        dataSize: s64;
        data: []u8;

        // Data that will be used for the OpenGL loading
        shaderId: u32;
    }

    // When loading a shader, we load the entire file into memory, and then point to the data for each stage. 
    // This is so we can free the memory when we're done with the shader.
    dataPtr: *u8;

    magic: u32 = SHADER_FILE_MAGIC;
    isSpirV: bool;
    stages: [..]Stage;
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
    originalData := data;
    defer free(originalData);

    shaderFile.dataPtr = data.data;

    if data.count < size_of(Shader_File.Header)
    {
        log_error("Shader file '%' is invalid; not enough data for header.", path);
        return false, shaderFile;
    }
    header := ReadFromStr(*data, Shader_File.Header);

    if header.magic != SHADER_FILE_MAGIC
    {
        log_error("Shader file '%' has invalid magic number: % (expected %)", path, header.magic, SHADER_FILE_MAGIC);
        return false, shaderFile;
    }
    shaderFile.magic = header.magic;
    shaderFile.isSpirV = header.isSpirV;

    array_resize(*shaderFile.stages, header.stageCount);

    for *shaderFile.stages
    {
        if data.count < size_of(SlangStage) + size_of(s64)
        {
            log_error("Shader file '%' is invalid; not enough data for stage %'s header.", path, it_index);
            return false, shaderFile;
        }
        it.stage = ReadFromStr(*data, SlangStage).*;

        entryPointLength := ReadFromStr(*data, s64).*;
        if data.count < entryPointLength
        {
            log_error("Shader file '%' is invalid; not enough data for stage %'s entry point - expected % bytes, got %.", path, it_index, entryPointLength, data.count);
            return false, shaderFile;
        }
        it.entryPoint = string.{
            data = data.data,
            count = entryPointLength
        };
        data.data += entryPointLength;
        data.count -= entryPointLength;

        if data.count < size_of(s64)
        {
            log_error("Shader file '%' is invalid; not enough data for stage %'s data size.", path, it_index);
            return false, shaderFile;
        }
        dataSize := ReadFromStr(*data, s64).*;
        
        if data.count < dataSize
        {
            log_error("Shader file '%' is invalid; not enough data for stage %'s SPIR-V code - expected % bytes, got %.", path, it_index, dataSize, data.count);
            return false, shaderFile;
        }
        it.data = .{
            data = data.data,
            count = dataSize
        };
        data.data += dataSize;
        data.count -= dataSize;
    }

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
        isSpirV = shader_file.isSpirV,
        stageCount = xx shader_file.stages.count
    };
    success &= file_write(*file, cast(*u8) *header, size_of(Shader_File.Header));

    for shader_file.stages
    {
        success &= file_write(*file, cast(*u8) *it.stage, size_of(SlangStage));
        success &= write_length_prefixed_string_to_file(*file, it.entryPoint);
        success &= file_write(*file, cast(*u8) *it.data.count, size_of(s64));
        success &= file_write(*file, cast(*u8) it.data.data, it.data.count);
    }

    if !success
    {
        log_error("Failed to write shader file '%'.", path);
        return false;
    }

    return success;
}

free_shader_file :: (shaderFile: *Shader_File)
{
    if shaderFile.dataPtr != null
        free(shaderFile.dataPtr);
    else
    {
        for *shaderFile.stages
        {
            if it.data.data != null
                free(it.data.data);
        }
    }

    array_free(shaderFile.stages);
}

#scope_file

#import "Basic";
#import "File";
#import "slang-jai";
#import "Utility";
