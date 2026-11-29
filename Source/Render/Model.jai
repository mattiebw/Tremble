Vertex :: struct
{
    position:  Vector3;
    normal:    Vector3;
    uv:        Vector2;
    textureId: u32;
}

Model_File_Header :: struct
{
    magic: u32;
    version: u32;
    modelCount: u32;
}

Object_Header :: struct
{
    vertexCount:      u32;
    indexCount:       u32;
    materialIndex:    u32;
    highestTextureId: u32;
}

Model :: struct
{
    objects: [..]Object;
}

Object :: struct
{
    vertices:         [..]Vertex;
    indices:          [..]u32;
    materialIndex:    u32;
    highestTextureId: u32;
}

MODEL_FILE_MAGIC:        u32 = 0x544D444C; // "TMDL", Tremble Model
MODEL_FILE_VERSION:      u32 = 1;          // Update this when the model file format changes in a way that is not backwards compatible.
MODEL_MAX_OBJECT_COUNT:  u32 = 1000;       // MAX_MODEL_COUNT         * size_of(Object) = 88000  bytes / 88kb
OBJECT_MAX_VERTEX_COUNT: u32 = 1000000;    // OBJECT_MAX_VERTEX_COUNT * size_of(Vertex) = 36000000 bytes / 32mb
OBJECT_MAX_INDEX_COUNT:  u32 = 1000000;    // OBJECT_MAX_INDEX_COUNT  * size_of(u32)    = 4000000  bytes / 4mb

#run
{
    assert(MODEL_MAX_OBJECT_COUNT  * size_of(Object) == 88000,    "comment is wrong, was: %", MODEL_MAX_OBJECT_COUNT  * size_of(Object));
    assert(OBJECT_MAX_VERTEX_COUNT * size_of(Vertex) == 36000000, "comment is wrong, was: %", OBJECT_MAX_VERTEX_COUNT * size_of(Vertex));
    assert(OBJECT_MAX_INDEX_COUNT  * size_of(u32)    == 4000000,  "comment is wrong, was: %", OBJECT_MAX_INDEX_COUNT  * size_of(u32));
}

load_model_from_file :: (using model: *Model, path: string) -> success: bool, error: string
{
    data := read_entire_file(path);
    if !data
        return false, tprint("Failed to read model file '%'.", path);
    defer free(data);

    success, error := load_model(model, data);
    return success, error;
}

load_model :: (using model: *Model, inData: string) -> success: bool, error: string
{
    data := inData;

    // Ok, now we can start parsing the model file.
    // First, check that we have enough data for the header.
    if data.count < size_of(Model_File_Header)
        return false, tprint("Model file is invalid; not enough data for header.");

    // Read the header and check that the magic matches.
    header := ReadFromStr(*data, Model_File_Header);
    if header.magic != MODEL_FILE_MAGIC
        return false, tprint("Model file does not have the correct magic number.");
    if header.version != MODEL_FILE_VERSION
        return false, tprint("Model file is not the correct version (was %, needs %).", header.version, MODEL_FILE_VERSION);

    // Safe guard against maliciously crafted files that could cause us to allocate too much memory.
    if header.modelCount > MODEL_MAX_OBJECT_COUNT
        return false, tprint("Model file is invalid; model count % is too large (limit: %).", header.modelCount, MODEL_MAX_OBJECT_COUNT);

    // Allocate the memory for our objects.
    array_resize(*model.objects, header.modelCount);

    // Now, read each object.
    for *model.objects
    {
        // Check that we have enough data for the object header.
        if data.count < size_of(Object_Header)
            return false, tprint("Model file is invalid; not enough data for object % header.", it_index);

        // Read the object header.
        objectHeader := ReadFromStr(*data, Object_Header);

        // Again, safe guard against maliciously crafted files that could cause us to allocate too much memory.
        if objectHeader.vertexCount > OBJECT_MAX_VERTEX_COUNT
            return false, tprint("Model file is invalid; object % vertex count % is too large (limit: %).", it_index, objectHeader.vertexCount, OBJECT_MAX_VERTEX_COUNT);
        if objectHeader.indexCount > OBJECT_MAX_INDEX_COUNT
            return false, tprint("Model file is invalid; object % index count % is too large (limit: %).", it_index, objectHeader.indexCount, OBJECT_MAX_INDEX_COUNT);

        // Allocate the memory for the vertices and indices.
        array_resize(*it.vertices, objectHeader.vertexCount);
        array_resize(*it.indices, objectHeader.indexCount);

        // And take other data from the object header.
        it.materialIndex = objectHeader.materialIndex;

        // Now, read the vertices and indices.
        // Check we have enough data, and then memcpy them directly into the arrays.
        vertDataSize := objectHeader.vertexCount * size_of(Vertex);
        if data.count < vertDataSize
            return false, tprint("Model file is invalid; not enough data for object %'s % vertices.", it_index, objectHeader.vertexCount);

        memcpy(it.vertices.data, data.data, vertDataSize);
        data.data += vertDataSize;
        data.count -= vertDataSize;

        indexDataSize := objectHeader.indexCount * size_of(u32);
        if data.count < indexDataSize
            return false, tprint("Model file is invalid; not enough data for object %'s % indices.", it_index, objectHeader.indexCount);

        memcpy(it.indices.data, data.data, indexDataSize);
        data.data += indexDataSize;
        data.count -= indexDataSize;
    }

    // We're done - but if there's any data left over, then the file is invalid.
    if data.count != 0
        return false, tprint("Model file has % extra bytes at the end.", data.count);
    else return true, "";
}

// mware(@todo): Check against the model file limits when serializing, and return an error if we exceed them. This is to prevent maliciously crafted models from causing us to allocate too much memory.
serialize_model :: (using model: *Model, writeFunc: #type (userData: *void, data: *void, size: s64) -> bool, userData: *void) -> success: bool
{
    header := Model_File_Header.{magic = MODEL_FILE_MAGIC, version = MODEL_FILE_VERSION, modelCount = xx model.objects.count};
    success := writeFunc(userData, xx *header, size_of(Model_File_Header));

    for model.objects
    {
        objectHeader := Object_Header.{vertexCount = xx it.vertices.count, indexCount = xx it.indices.count, materialIndex = xx it.materialIndex, highestTextureId = it.highestTextureId};
        success &= writeFunc(userData, xx *objectHeader, size_of(Object_Header));
        success &= writeFunc(userData, xx it.vertices.data, it.vertices.count * size_of(Vertex));
        success &= writeFunc(userData, xx it.indices.data, it.indices.count * size_of(u32));
    }

    return success;
}

export_model :: (using model: *Model, path: string) -> success: bool, error: string
{
    file, success := file_open(path, for_writing = true);
    if !success
        return false, tprint("Failed to open model file '%' for writing.", path);

    success = serialize_model(model, (file: *void, data: *void, size: s64) -> bool {
        return file_write(file, data, size);
    }, cast(*void) *file);

    if !success
        return false, tprint("Failed to write model file '%'.", path);
    
    return true, "";
}

free_model :: (using model: *Model)
{
    for model.objects
    {
        array_free(it.vertices);
        array_free(it.indices);
    }

    array_free(model.objects);
}

#scope_file

#import "Basic";
#import "File";
#import "Math";
#import "Utility";
