load_model :: (path: string, outModel: *Model) -> success: bool, error: string
{
    scene := aiImportFile(to_c_string(path), xx aiPostProcessSteps.Triangulate | aiPostProcessSteps.JoinIdenticalVertices);
    defer aiReleaseImport(scene);

    if !scene || scene.mFlags & xx AI_SCENE_FLAGS_INCOMPLETE || !scene.mRootNode
        return false, tprint("Assimp failed to load model '%': %", path, to_string(aiGetErrorString()));

    if scene.mNumMeshes > MODEL_MAX_OBJECT_COUNT
        return false, tprint("Model '%' has too many objects (%); maximum is %.", path, scene.mNumMeshes, MODEL_MAX_OBJECT_COUNT);
    array_resize(*outModel.objects, scene.mNumMeshes);

    for 0..scene.mNumMeshes - 1
    {
        mesh := scene.mMeshes[it];
        outMesh := *outModel.objects[it];

        if mesh.mNumVertices > OBJECT_MAX_VERTEX_COUNT
            return false, tprint("Object % of model '%' has too many vertices (%); maximum is %.", it, path, mesh.mNumVertices, OBJECT_MAX_VERTEX_COUNT);
        if mesh.mNumFaces > OBJECT_MAX_INDEX_COUNT / 3
            return false, tprint("Object % of model '%' has too many faces (%); maximum is %.", it, path, mesh.mNumFaces, OBJECT_MAX_INDEX_COUNT / 3);

        outMesh.materialIndex = mesh.mMaterialIndex;

        array_resize(*outMesh.vertices, mesh.mNumVertices);
        array_resize(*outMesh.indices, mesh.mNumFaces * 3);

        for 0..mesh.mNumVertices - 1
        {
            vertex := mesh.mVertices[it];
            outVertex := *outMesh.vertices[it];

            outVertex.position = .{vertex.x, vertex.y, vertex.z};
            if mesh.mNormals
            {
                normal := mesh.mNormals[it];
                outVertex.normal = .{normal.x, normal.y, normal.z};
            }
            else
                outVertex.normal = .{0.0, 0.0, 0.0};

            if mesh.mTextureCoords[0]
            {
                texCoord := mesh.mTextureCoords[0][it];
                outVertex.uv = .{texCoord.x, texCoord.y};
            }
            else
                outVertex.uv = .{0.0, 0.0};
        }

        for 0..mesh.mNumFaces - 1
        {
            face := mesh.mFaces[it];
            if face.mNumIndices != 3
                return false, tprint("Mesh % of model '%' has a non-triangular face at index %.", it, path, it);

            outMesh.indices[it * 3 + 0] = face.mIndices[0];
            outMesh.indices[it * 3 + 1] = face.mIndices[1];
            outMesh.indices[it * 3 + 2] = face.mIndices[2];
        }
    }

    return true, "";
}

#scope_file

#load "../../Source/Render/Model.jai"; // Yuck.

#import "assimp-jai";
