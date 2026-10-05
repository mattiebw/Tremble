# TREMBLE

A small multiplayer FPS. See if you can guess what inspired it.

### TODO
- Basic OpenGL 3D renderer
    - Mesh importing
        - Allow for multiple materials - split into multiple models
    - Shader export and loading
    - Mesh rendering
    - Basic mesh lighting (point lights?)
    - Decals?
- Entity system
    - Entity component system?
    - Or fat struct entities?
- Create and include Box3D bindings for physics
    - Ray casting
    - Character movement
- Export entities to FGD for use in TrenchBroom
- Preprocess TrenchBroom maps to meshes
    - Generate meshes
    - Combine into larger meshes and optimize? Culling?
    - Generate physics meshes? Brushes are probably simple enough to directly use as physics meshes
