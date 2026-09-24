Vertex :: struct
{
    position: Vector3;
    normal:   Vector3;
    uv:       Vector2;
}

Model_File_Header :: struct
{
    magic: u32;
    version: u32;
    modelCount: u32;
}

Mesh_Header :: struct
{
    vertexCount: u32;
    indexCount:  u32;
}

Model :: struct
{
    meshes: [..]Mesh;
}

Mesh :: struct
{
    vertices: [..]Vertex;
    indices:  [..]u32;
}

MODEL_FILE_MAGIC:      u32 = 0x544D444C; // "TMDL", Tremble Model
MODEL_FILE_VERSION:    u32 = 1;          // Update this when the model file format changes in a way that is not backwards compatible.
MODEL_MAX_MESH_COUNT:  u32 = 1000;       // MAX_MODEL_COUNT       * size_of(Mesh)   = 80000    bytes / 80kb
MESH_MAX_VERTEX_COUNT: u32 = 1000000;    // MESH_MAX_VERTEX_COUNT * size_of(Vertex) = 32000000 bytes / 32mb
MESH_MAX_INDEX_COUNT:  u32 = 1000000;    // MESH_MAX_INDEX_COUNT  * size_of(u32)    = 4000000  bytes / 4mb

#run
{
    now := current_time_monotonic();
    assert(MODEL_MAX_MESH_COUNT * size_of(Mesh) == 80000, "comment is wrong");
    assert(MESH_MAX_VERTEX_COUNT * size_of(Vertex) == 32000000, "comment is wrong");
    assert(MESH_MAX_INDEX_COUNT * size_of(u32) == 4000000, "comment is wrong");
}

load_model :: (using model: *Model, path: string) -> success: bool, error: string
{
    // Load a model from our custom format.
    // First, open the file.
    data, success := read_entire_file(path);
    if !success
        return false, tprint("Failed to read model file '%'.", path);
    defer free(data.data);

    // Ok, now we can start parsing the model file.
    // First, check that we have enough data for the header.
    if data.count < size_of(Model_File_Header)
        return false, tprint("Model file '%' is invalid; not enough data for header.", path);

    // Read the header and check that the magic matches.
    header := ReadFromStr(*data, Model_File_Header);
    if header.magic != MODEL_FILE_MAGIC
        return false, tprint("Model file '%' does not have the correct magic number.", path);
    if header.version != MODEL_FILE_VERSION
        return false, tprint("Model file '%' is not the correct version (was %, needs %).", path, header.version, MODEL_FILE_VERSION);

    // Safe guard against maliciously crafted files that could cause us to allocate too much memory.
    if header.modelCount > MODEL_MAX_MESH_COUNT
        return false, tprint("Model file '%' is invalid; model count % is too large (limit: %).", path, header.modelCount, MODEL_MAX_MESH_COUNT);

    // Allocate the memory for our meshes.
    array_resize(*model.meshes, header.modelCount);

    // Now, read each mesh.
    for model.meshes
    {
        // Check that we have enough data for the mesh header.
        if data.count < size_of(Mesh_Header)
            return false, tprint("Model file '%' is invalid; not enough data for mesh % header.", path, it_index);

        // Read the mesh header.
        meshHeader := ReadFromStr(*data, Mesh_Header);

        // Again, safe guard against maliciously crafted files that could cause us to allocate too much memory.
        if meshHeader.vertexCount > MESH_MAX_VERTEX_COUNT
            return false, tprint("Model file '%' is invalid; mesh % vertex count % is too large (limit: %).", path, it_index, meshHeader.vertexCount, MESH_MAX_VERTEX_COUNT);
        if meshHeader.indexCount > MESH_MAX_INDEX_COUNT
            return false, tprint("Model file '%' is invalid; mesh % index count % is too large (limit: %).", path, it_index, meshHeader.indexCount, MESH_MAX_INDEX_COUNT);

        // Allocate the memory for the vertices and indices.
        array_resize(*it.vertices, meshHeader.vertexCount);
        array_resize(*it.indices, meshHeader.indexCount);

        // Now, read the vertices and indices.
        // Check we have enough data, and then memcpy them directly into the arrays.
        if data.count < (meshHeader.vertexCount * size_of(Vertex))
            return false, tprint("Model file '%' is invalid; not enough data for mesh %'s % vertices.", path, it_index, meshHeader.vertexCount);

        memcpy(it.vertices.data, data.data, meshHeader.vertexCount * size_of(Vertex));
        data.data += meshHeader.vertexCount * size_of(Vertex);

        if data.count < (meshHeader.indexCount * size_of(u32))
            return false, tprint("Model file '%' is invalid; not enough data for mesh %'s % indices.", path, it_index, meshHeader.indexCount);

        memcpy(it.indices.data, data.data, meshHeader.indexCount * size_of(u32));
        data.data += meshHeader.indexCount * size_of(u32);
    }

    // We're done. Send a warning if there's extra data at the end of the file, but no need to fail.
    return true, ifx data.count == 0 then "" else tprint("Model file '%' has % extra bytes at the end.", path, data.count);
}

export_model :: (using model: *Model, path: string) -> success: bool, error: string
{
    file, success := file_open(path, for_writing = true);
    if !success
        return false, tprint("Failed to open model file '%' for writing.", path);

    header := Model_File_Header.{magic = MODEL_FILE_MAGIC, version = MODEL_FILE_VERSION, modelCount = xx model.meshes.count};
    success &= file_write(*file, cast(*u8) *header, size_of(Model_File_Header));

    for model.meshes
    {
        meshHeader := Mesh_Header.{vertexCount = xx it.vertices.count, indexCount = xx it.indices.count};
        success &= file_write(*file, cast(*u8) *meshHeader, size_of(Mesh_Header));
        success &= file_write(*file, cast(*u8) it.vertices.data, it.vertices.count * size_of(Vertex));
        success &= file_write(*file, cast(*u8) it.indices.data, it.indices.count * size_of(u32));
    }

    if !success
        return false, tprint("Failed to write model file '%'.", path);
    
    return true, "";
}

free_model :: (using model: *Model)
{
    for model.meshes
    {
        array_free(it.vertices);
        array_free(it.indices);
    }

    array_free(model.meshes);
}

#import "Basic";
#import "File";
#import "Math";
#import "Utility";
