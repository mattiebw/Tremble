Vertex :: struct
{
    position:  Vector3;
    normal:    Vector3;
    uv:        Vector2;
}

Model_File_Header :: struct
{
    magic:            u32;
    version:          u32;
    objectCount:      u32;
    meshCount:        u32; // If >0, then the model file also contains rendering meshes.
}

Object_Header :: struct
{
    vertexCount:      u32;
    indexCount:       u32;
    materialIndex:    u32;
}

Model :: struct
{
    objects: [..]Object;
    meshes:  [..]Object;
}

Object :: struct
{
    vertices:         [..]Vertex;
    indices:          [..]u32;
    materialIndex:    u32;
}

MODEL_FILE_MAGIC:        u32 = 0x544D444C; // "TMDL", Tremble Model
MODEL_FILE_VERSION:      u32 = 1;          // Update this when the model file format changes in a way that is not backwards compatible.
MODEL_MAX_OBJECT_COUNT:  u32 = 1000;       // MAX_MODEL_COUNT         * size_of(Object) = 88000  bytes / 88kb
OBJECT_MAX_VERTEX_COUNT: u32 = 1000000;    // OBJECT_MAX_VERTEX_COUNT * size_of(Vertex) = 32000000 bytes / 32mb
OBJECT_MAX_INDEX_COUNT:  u32 = 1000000;    // OBJECT_MAX_INDEX_COUNT  * size_of(u32)    = 4000000  bytes / 4mb

#run
{
    assert(MODEL_MAX_OBJECT_COUNT  * size_of(Object) == 88000,    "comment is wrong, was: %", MODEL_MAX_OBJECT_COUNT  * size_of(Object));
    assert(OBJECT_MAX_VERTEX_COUNT * size_of(Vertex) == 32000000, "comment is wrong, was: %", OBJECT_MAX_VERTEX_COUNT * size_of(Vertex));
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

load_model :: (using model: *Model, inData: string) -> success: bool, error: string, outData: string
{
    data := inData;

    // Ok, now we can start parsing the model file.
    // First, check that we have enough data for the header.
    if data.count < size_of(Model_File_Header)
        return false, tprint("Model file is invalid; not enough data for header."), data;

    // Read the header and check that the magic matches.
    header := ReadFromStr(*data, Model_File_Header);
    if header.magic != MODEL_FILE_MAGIC
        return false, tprint("Model file does not have the correct magic number."), data;
    if header.version != MODEL_FILE_VERSION
        return false, tprint("Model file is not the correct version (was %, needs %).", header.version, MODEL_FILE_VERSION), data;

    // Safe guard against maliciously crafted files that could cause us to allocate too much memory.
    if header.objectCount > MODEL_MAX_OBJECT_COUNT
        return false, tprint("Model file is invalid; model count % is too large (limit: %).", header.objectCount, MODEL_MAX_OBJECT_COUNT), data;
    if header.meshCount > MODEL_MAX_OBJECT_COUNT
        return false, tprint("Model file is invalid; mesh count % is too large (limit: %).", header.meshCount, MODEL_MAX_OBJECT_COUNT), data;

    // Allocate the memory for our objects.
    array_resize(*model.objects, header.objectCount);
    array_resize(*model.meshes,  header.meshCount);

    parse_object :: (data: *string, obj: *Object, it_index: s64) -> success: bool, error: string
    {
        // Check that we have enough data for the object header.
        if data.count < size_of(Object_Header)
            return false, tprint("Model file is invalid; not enough data for object %'s header.", it_index);

        // Read the object header.
        objectHeader := ReadFromStr(data, Object_Header);

        // Again, safe guard against maliciously crafted files that could cause us to allocate too much memory.
        if objectHeader.vertexCount > OBJECT_MAX_VERTEX_COUNT
            return false, tprint("Model file is invalid; object % vertex count % is too large (limit: %).", it_index, objectHeader.vertexCount, OBJECT_MAX_VERTEX_COUNT);
        if objectHeader.indexCount > OBJECT_MAX_INDEX_COUNT
            return false, tprint("Model file is invalid; object % index count % is too large (limit: %).", it_index, objectHeader.indexCount, OBJECT_MAX_INDEX_COUNT);

        // Allocate the memory for the vertices and indices.
        array_resize(*obj.vertices, objectHeader.vertexCount);
        array_resize(*obj.indices, objectHeader.indexCount);

        // And take other data from the object header.
        obj.materialIndex = objectHeader.materialIndex;

        // Now, read the vertices and indices.
        // Check we have enough data, and then memcpy them directly into the arrays.
        vertDataSize := objectHeader.vertexCount * size_of(Vertex);
        if data.count < vertDataSize
            return false, tprint("Model file is invalid; not enough data for object %'s % vertices.", it_index, objectHeader.vertexCount);

        memcpy(obj.vertices.data, data.data, vertDataSize);
        data.data += vertDataSize;
        data.count -= vertDataSize;

        indexDataSize := objectHeader.indexCount * size_of(u32);
        if data.count < indexDataSize
            return false, tprint("Model file is invalid; not enough data for object %'s % indices.", it_index, objectHeader.indexCount);

        memcpy(obj.indices.data, data.data, indexDataSize);
        data.data += indexDataSize;
        data.count -= indexDataSize;

        return true, "";
    }

    // Now, read each object.
    for *model.objects
    {
        success, error := parse_object(*data, it, it_index);
        if !success
            return false, error, data;
    }

    for *model.meshes
    {
        success, error := parse_object(*data, it, it_index);
        if !success
            return false, error, data;
    }

    // We're done - but if there's any data left over, then the file is invalid.
    if data.count != 0
        return false, tprint("Model file has % extra bytes at the end.", data.count), data;
    else return true, "", data;
}

// mware(@todo): Check against the model file limits when serializing, and return an error if we exceed them. This is to prevent maliciously crafted models from causing us to allocate too much memory.
serialize_model :: (using model: *Model, writeFunc: #type (userData: *void, data: *void, size: s64) -> bool, userData: *void) -> success: bool
{
    header := Model_File_Header.{magic = MODEL_FILE_MAGIC, version = MODEL_FILE_VERSION, objectCount = xx model.objects.count, meshCount = xx model.meshes.count};
    success := writeFunc(userData, xx *header, size_of(Model_File_Header));

    SerializeObject :: (obj: *Object) #expand
    {
        objectHeader := Object_Header.{vertexCount = xx obj.vertices.count, indexCount = xx obj.indices.count, materialIndex = xx obj.materialIndex};
        success &= writeFunc(userData, xx *objectHeader, size_of(Object_Header));
        success &= writeFunc(userData, xx obj.vertices.data, obj.vertices.count * size_of(Vertex));
        success &= writeFunc(userData, xx obj.indices.data, obj.indices.count * size_of(u32));
    }

    for *model.objects
        SerializeObject(it);

    for *model.meshes
        SerializeObject(it);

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

    for model.meshes
    {
        array_free(it.vertices);
        array_free(it.indices);
    }

    array_free(model.objects);
    array_free(model.meshes);
}

#scope_file

#import "Basic";
#import "File";
#import "Math";
#import "Utility";
