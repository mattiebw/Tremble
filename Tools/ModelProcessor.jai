assimp_test :: ()
{
    now := current_time_monotonic();

    scene := aiImportFile("D:/Uni/ProgrammingSystems/TREMBLE/Content/Model/Suzanne.glb",
        xx aiPostProcessSteps.Triangulate | aiPostProcessSteps.JoinIdenticalVertices);

    if !scene || scene.mFlags & xx AI_SCENE_FLAGS_INCOMPLETE || !scene.mRootNode
    {
        log("Assimp failed to load model: %", aiGetErrorString(), flags = Log_Flags.ERROR);
        return;
    }

    log("Assimp loaded model successfully. Mesh count: %; Material count: %",
        scene.mNumMeshes, scene.mNumMaterials);

    for 0..scene.mNumMeshes - 1
    {
        mesh := scene.mMeshes[it];
        log("Mesh %: Vertices: %; Faces: %", it, mesh.mNumVertices, mesh.mNumFaces);
    }

    aiReleaseImport(scene);

    end := current_time_monotonic();
    log("Monkey model processing took %ms.", to_milliseconds(end - now));
}

#import "assimp-jai";
