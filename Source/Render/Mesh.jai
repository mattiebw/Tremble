Mesh :: struct
{
    vao, vbo, ebo: u32;
    indexCount: u32;
}

load_meshes_from_model :: (model: *Model) -> meshes: [..]Mesh
{
    out: [..]Mesh;

    for model.objects
    {
        mesh := array_add(*out);
        mesh.indexCount = xx it.indices.count;

        glGenVertexArrays(1, *mesh.vao);
        glGenBuffers(1, *mesh.vbo);
        glGenBuffers(1, *mesh.ebo);

        glBindVertexArray(mesh.vao);

        glBindBuffer(GL_ARRAY_BUFFER, mesh.vbo);
        glBufferData(GL_ARRAY_BUFFER, it.vertices.count * size_of(Vertex), it.vertices.data, GL_STATIC_DRAW);
        
        glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, mesh.ebo);
        glBufferData(GL_ELEMENT_ARRAY_BUFFER, it.indices.count * size_of(u32), it.indices.data, GL_STATIC_DRAW);

        glEnableVertexAttribArray(0);
        glEnableVertexAttribArray(1);
        glEnableVertexAttribArray(2);
        glEnableVertexAttribArray(3);
        glVertexAttribPointer( 0, 3, GL_FLOAT, GL_FALSE, size_of(Vertex), xx 0);
        glVertexAttribPointer( 1, 3, GL_FLOAT, GL_FALSE, size_of(Vertex), xx #run offset_of(Vertex, "normal"));
        glVertexAttribPointer( 2, 2, GL_FLOAT, GL_FALSE, size_of(Vertex), xx #run offset_of(Vertex, "uv"));
        glVertexAttribIPointer(3, 1, GL_UNSIGNED_INT, size_of(Vertex), xx #run offset_of(Vertex, "textureId"));
    }

    return out;
}

free_mesh :: (mesh: *Mesh)
{
    glDeleteBuffers(1, *mesh.vbo);
    glDeleteBuffers(1, *mesh.ebo);
    glDeleteVertexArrays(1, *mesh.vao);
}

free_mesh_array :: (meshes: []Mesh)
{
    for meshes
        free_mesh(*it);
    array_free(meshes);
}

#scope_file

using gl;

#import "Basic";
#import "GL"(ENABLE_ALL_EXTENSIONS = true);
#import "Utility";
