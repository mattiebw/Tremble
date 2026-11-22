model_processor_cook :: (state: *void, info: *Asset_Cook_Info) -> success: bool
{
    outWithExtension := path_ensure_extension(info.outPath, MODEL_FORMAT);

    scene := aiImportFile(to_c_string(info.inPath), xx aiPostProcessSteps.Triangulate | aiPostProcessSteps.JoinIdenticalVertices);
    defer aiReleaseImport(scene);

    if !scene || scene.mFlags & xx AI_SCENE_FLAGS_INCOMPLETE || !scene.mRootNode
    {
        array_add(*info.errors, tprint("Assimp failed to load model '%': %", info.inPath, to_string(aiGetErrorString())));
        return false;   
    }
    
    if scene.mNumMeshes > MODEL_MAX_OBJECT_COUNT
    {
        array_add(*info.errors, tprint("Model '%' has too many objects (%); maximum is %.", info.inPath, scene.mNumMeshes, MODEL_MAX_OBJECT_COUNT));
        return false;   
    }

    model: Model;
    defer free_model(*model);
    array_resize(*model.objects, scene.mNumMeshes);

    for meshIndex : 0..scene.mNumMeshes - 1
    {
        mesh := scene.mMeshes[meshIndex];
        outMesh := *model.objects[meshIndex];

        if mesh.mNumVertices > OBJECT_MAX_VERTEX_COUNT
        {
            array_add(*info.errors, tprint("Object % of model has too many vertices (%); maximum is %.", meshIndex, mesh.mNumVertices, OBJECT_MAX_VERTEX_COUNT));
            return false;   
        }

        if mesh.mNumFaces > OBJECT_MAX_INDEX_COUNT / 3
        {
            array_add(*info.errors, tprint("Object % of model has too many faces (%); maximum is %.", meshIndex, mesh.mNumFaces, OBJECT_MAX_INDEX_COUNT / 3));
            return false;   
        }

        outMesh.materialIndex = mesh.mMaterialIndex;

        array_resize(*outMesh.vertices, mesh.mNumVertices);
        array_resize(*outMesh.indices, mesh.mNumFaces * 3);

        for vertexIndex : 0..mesh.mNumVertices - 1
        {
            vertex := mesh.mVertices[vertexIndex];
            outVertex := *outMesh.vertices[vertexIndex];

            outVertex.position = .{vertex.x, vertex.y, vertex.z};
            if mesh.mNormals
            {
                normal := mesh.mNormals[vertexIndex];
                outVertex.normal = .{normal.x, normal.y, normal.z};
            }
            else
                outVertex.normal = .{0.0, 0.0, 0.0};

            if mesh.mTextureCoords[0]
            {
                texCoord := mesh.mTextureCoords[0][vertexIndex];
                outVertex.uv = .{texCoord.x, texCoord.y};
            }
            else
                outVertex.uv = .{0.0, 0.0};
        }

        for faceIndex : 0..mesh.mNumFaces - 1
        {
            face := mesh.mFaces[faceIndex];
            if face.mNumIndices != 3
            {
                array_add(*info.errors, tprint("Mesh % of model has a non-triangular face at index %.", meshIndex, faceIndex));
                return false;
            }

            outMesh.indices[faceIndex * 3 + 0] = face.mIndices[0];
            outMesh.indices[faceIndex * 3 + 1] = face.mIndices[1];
            outMesh.indices[faceIndex * 3 + 2] = face.mIndices[2];
        }
    }

    success, error := export_model(*model, outWithExtension);
    if !success
    {
        array_add(*info.errors, tprint("Failed to export model: %", error));
        return false;
    }

    return true;
}

MODEL_FORMAT :: "tmdl";

#scope_file

#load "../../Source/Render/Model.jai"; // Yuck.

#import "assimp-jai";
