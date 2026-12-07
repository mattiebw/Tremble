Renderer :: struct
{
    game:              *Game;
    glContext:         SDL_GLContext;
    currentMaterial:   *MaterialAsset;
    camera:            *Camera;
    vpMatrix:          Matrix4;
    constantsUBO:     GLuint;

    worldText:         Text_Batch;
    screenspaceText:   Text_Batch;

    // Test stuff
    hue: float;

    // Default assets
    defaultMaterial:       Asset_Ref(MaterialAsset);
    defaultFontShader:     Asset_Ref(ShaderAsset);
    defaultFont:           Asset_Ref(FontAsset);
    defaultSkyboxModel:    Asset_Ref(ModelAsset);
    defaultSkyboxMaterial: Asset_Ref(MaterialAsset);
}

Text_Batch :: struct
{
    verts:      [..]Text_Vertex;
    vertIndex:  s32;
    indices:    [..]u32;
    indexIndex: s32;

    vao:        GLuint;
    vbo:        GLuint;
    vboSize:    s32;
    ebo:        GLuint;
    eboSize:    s32;
}

Camera :: struct
{
    position:    Vector3;
    rotation:    Vector3;
    verticalFov: float = 90.0;
    nearPlane:   float = 0.1;
    farPlane:    float = 3000.0;
}

Constants :: struct
{
    model: Matrix4 = Matrix4_Identity;
    mvp:   Matrix4 = Matrix4_Identity;
    time:  float   = 0.0;
}

init_renderer :: (using renderer: *Renderer, inGame: *Game) -> bool
{
    game = inGame;
    now := current_time_monotonic();

    glContext = SDL_GL_CreateContext(game.window);
    if !glContext
    {
        log_render_error_box("Failed to create OpenGL context: %", to_string(SDL_GetError()));
        return false;
    }

    gl_load(*gl, xx SDL_GL_GetProcAddress);
    if !glGetString
    {
        log_render_error_box("Failed to load OpenGL functions.");
        return false;
    }

    log_render("GL Vendor:  %", to_string(glGetString(GL_VENDOR)));
    log_render("GL Version: %", to_string(glGetString(GL_VERSION)));

    success := SDL_GL_MakeCurrent(game.window, glContext);
    if !success
    {
        log_render_error_box("Failed to make OpenGL context current: %", to_string(SDL_GetError()));
        return false;
    }

    glViewport(0, 0, xx game.windowWidth, xx game.windowHeight);

    if g_Args.glDebug
    {
        glEnable(GL_DEBUG_OUTPUT);
        gl_enable_debug_output(g_Args.glDebugBreak);
    }

    // Create buffers.
    glGenBuffers(1, *constantsUBO);

    text_batch_init(renderer, *renderer.worldText);
    text_batch_init(renderer, *renderer.screenspaceText);
    
    end := current_time_monotonic();
    log_render("OpenGL context creation took %ms.", to_milliseconds(end - now));

    return true;
}

load_default_assets :: (using renderer: *Renderer) -> bool
{
    defaultMaterial = get_asset_from_path(MaterialAsset, "Materials/Default");
    if !defaultMaterial
    {
        log_render_error("Failed to get default material.");
        return false;
    }

    defaultFontShader = get_asset_from_path(ShaderAsset, "Shaders/Text");
    if !defaultFontShader
    {
        log_render_error("Failed to get default font shader.");
        return false;
    }

    defaultFont = get_asset_from_path(FontAsset, "Fonts/OpenSans-Regular");
    if !defaultFont
    {
        log_render_error("Failed to get default font.");
        return false;
    }

    defaultSkyboxModel = get_asset_from_path(ModelAsset, "Models/Skybox");
    if !defaultSkyboxModel
    {
        log_render_error("Failed to get default skybox model.");
        return false;
    }

    defaultSkyboxMaterial = get_asset_from_path(MaterialAsset, "Materials/Skybox");
    if !defaultSkyboxMaterial
    {
        log_render_error("Failed to get default skybox material.");
        return false;
    }

    return true;
}

update_viewport :: (using renderer: *Renderer)
{
    glViewport(0, 0, xx game.windowWidth, xx game.windowHeight);
}

begin_frame :: (using renderer: *Renderer)
{
    glViewport(0, 0, xx game.windowWidth, xx game.windowHeight);

    glClear(GL_DEPTH_BUFFER_BIT);

    glDisable(GL_CULL_FACE);
    glDisable(GL_DEPTH_TEST);

    set_camera_no_translation(renderer, renderer.camera);
    bind_material(renderer, defaultSkyboxMaterial.asset);
    mat: []Asset_Ref(MaterialAsset) = .[defaultSkyboxMaterial];
    tf: Transform;
    draw_model(renderer, defaultSkyboxModel.asset, *tf, mat);
    set_camera(renderer, renderer.camera);

    glEnable(GL_DEPTH_TEST);
    glEnable(GL_CULL_FACE);
    glEnable(GL_BLEND);
    glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);
    glCullFace(GL_BACK);
}

set_camera :: (using renderer: *Renderer, newCam: *Camera)
{
    camera = newCam;
    if !camera
        vpMatrix = Matrix4_Identity;
    else
    {
        pMatrix := projection_matrix_from_camera(camera, g_Game);
        vpMatrix = multiply(pMatrix, view_matrix_from_camera(camera));
    }
}

set_camera_no_translation :: (using renderer: *Renderer, newCam: *Camera)
{
    camera = newCam;
    if !camera
        vpMatrix = Matrix4_Identity;
    else
    {
        pMatrix := projection_matrix_from_camera(camera, g_Game);
        viewMat := view_matrix_from_camera(camera, false);
        vpMatrix = multiply(pMatrix, viewMat);
    }
}

end_frame :: (using renderer: *Renderer)
{
    currentMaterial = null;
    SDL_GL_SwapWindow(game.window);
}

update_constants_ubo :: (using renderer: *Renderer, transform: *Transform)
{
    tfs: Constants;
    tfs.model = transformation_matrix_from_transform(transform);
    tfs.mvp   = vpMatrix * tfs.model;
    tfs.time  = g_Game.time;

    // mware(@todo): this should not be hardcoded - shaders should have metadata that describes what index the transforms UBO is bound to.
    // also, we should have a more generic way to do this
    glBindBufferBase(GL_UNIFORM_BUFFER, 0, constantsUBO);
    glNamedBufferData(constantsUBO, xx size_of(Constants), *tfs, GL_DYNAMIC_DRAW);
}

draw_mesh :: (using renderer: *Renderer, mesh: *Mesh, transform: *Transform, material: *MaterialAsset)
{
    bind_material(renderer, material);

    update_constants_ubo(renderer, transform);

    glBindVertexArray(mesh.vao);
    glDrawElements(GL_TRIANGLES, mesh.indexCount, GL_UNSIGNED_INT, null);
}

draw_model :: (using renderer: *Renderer, model: *ModelAsset, transform: *Transform, materials: []Asset_Ref(MaterialAsset))
{
    for *model.glMeshes
    {
        material := ifx materials && materials.count > it.materialIndex then materials[it.materialIndex].asset else renderer.defaultMaterial.asset;
        draw_mesh(renderer, it, transform, material);
    }
}

shutdown_renderer :: (using renderer: *Renderer)
{
    text_batch_destroy(renderer, *renderer.worldText);
    text_batch_destroy(renderer, *renderer.screenspaceText);

    if constantsUBO != 0
        glDeleteBuffers(1, *constantsUBO);

    if glContext
    {
        SDL_GL_DestroyContext(glContext);
        glContext = null;
    }
}

text_batch_init :: (using renderer: *Renderer, batch: *Text_Batch)
{
    glGenVertexArrays(1, *batch.vao);
    glGenBuffers(1, *batch.vbo);
    glGenBuffers(1, *batch.ebo);
    glBindVertexArray(batch.vao);

    // Init buffers to 128 
    array_resize(*batch.verts, 128);
    glBindBuffer(GL_ARRAY_BUFFER, batch.vbo);
    glBufferData(GL_ARRAY_BUFFER, batch.verts.count * size_of(Text_Vertex), batch.verts.data, GL_DYNAMIC_DRAW);
    batch.vboSize = xx batch.verts.count;

    array_resize(*batch.indices, 384);
    text_batch_setup_indices(batch, 0, xx (batch.indices.count - 1));
    glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, batch.ebo);
    glBufferData(GL_ELEMENT_ARRAY_BUFFER, batch.indices.count * size_of(u32), batch.indices.data, GL_DYNAMIC_DRAW);
    batch.eboSize = xx batch.indices.count;

    glEnableVertexAttribArray(0);
    glEnableVertexAttribArray(1);
    glEnableVertexAttribArray(2);
    glVertexAttribPointer(0, 3, GL_FLOAT, GL_FALSE, size_of(Text_Vertex), xx 0);
    glVertexAttribPointer(1, 4, GL_FLOAT, GL_FALSE, size_of(Text_Vertex), xx #run offset_of(Text_Vertex, "color"));
    glVertexAttribPointer(2, 2, GL_FLOAT, GL_FALSE, size_of(Text_Vertex), xx #run offset_of(Text_Vertex, "uv"));
}

text_batch_setup_indices :: (batch: *Text_Batch, minIndex: s32, maxIndex: s32)
{
    // mware(@todo): this sucks
    QUAD :: u32.[0, 1, 2, 2, 3, 0];

    for minIndex..maxIndex
        batch.indices[it] = cast(u32)(it / 6 * 4) + QUAD[it % 6];
}

text_batch_flush :: (using renderer: *Renderer, batch: *Text_Batch)
{
    glBindVertexArray(batch.vao);

    glBindBuffer(GL_ARRAY_BUFFER, batch.vbo);
    if batch.vertIndex > batch.vboSize
    {
        glBufferData(GL_ARRAY_BUFFER, batch.verts.count * size_of(Text_Vertex), batch.verts.data, GL_DYNAMIC_DRAW);
        batch.vboSize = xx batch.verts.count;
    }
    else
        glBufferSubData(GL_ARRAY_BUFFER, 0, batch.vertIndex * size_of(Text_Vertex), batch.verts.data);

    if batch.indices.count > batch.eboSize
    {
        glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, batch.ebo);
        glBufferData(GL_ELEMENT_ARRAY_BUFFER, batch.indices.count * size_of(u32), batch.indices.data, GL_DYNAMIC_DRAW);
        batch.eboSize = xx batch.indices.count;
    }

    glDrawElements(GL_TRIANGLES, xx batch.indexIndex, GL_UNSIGNED_INT, null);

    batch.vertIndex = 0;
    batch.indexIndex = 0;
}

text_batch_destroy :: (using renderer: *Renderer, batch: *Text_Batch)
{
    array_free(batch.verts);
    array_free(batch.indices);
    if batch.vao != 0
        glDeleteVertexArrays(1, *batch.vao);
    if batch.vbo != 0
        glDeleteBuffers(1, *batch.vbo);
    if batch.ebo != 0
        glDeleteBuffers(1, *batch.ebo);
}

text_batch_add_text :: (batch: *Text_Batch, text: string, tf: *Transform, font: *FontAsset, color: Vector4)
{
    tfMat   := transformation_matrix_from_transform(tf);
    fsScale := 1.0 / (font.msdf.metrics.ascender - font.msdf.metrics.descender);

    w, h := measure_string(font, text);
    pen: Vector2;
    pen.x = -w / 2.0;

    for text
    {
        if batch.indexIndex > batch.indices.count - 6
        {
            oldSize := batch.indices.count;
            array_resize(*batch.indices, batch.indices.count * 2);
            text_batch_setup_indices(batch, xx oldSize, xx (batch.indices.count - 1));
        }

        if batch.vertIndex > batch.verts.count - 4
            array_resize(*batch.verts, batch.verts.count * 2);

        if it ==
        {
            case #char "\r";
                continue;
            case #char "\n";
                pen.x = 0.0;
                pen.y -= font.msdf.metrics.lineHeight * fsScale;
                continue;
            case #char "\t";
                found, space := table_find(*font.characterMap, #char " ");
                if found
                    pen.x += space.advance * fsScale * 4.0;
                else
                    pen.x += 4.0 * fsScale;
                continue;
        }

        found, g := table_find(*font.characterMap, xx it);
        if !found
        {
            found, g = table_find(*font.characterMap, #char "?");
            if !found
            {
                log_render_error("Font does not contain a glyph for character '%', or a replacement glyph.", it);
                continue;
            }
        }

        texelWidth  := 1.0 / font.msdf.atlas.width;
        texelHeight := 1.0 / font.msdf.atlas.height;
        uvMin       := Vector2.{ g.atlasBounds.left  * texelWidth, g.atlasBounds.bottom * texelHeight };
        uvMax       := Vector2.{ g.atlasBounds.right * texelWidth, g.atlasBounds.top    * texelHeight };

        quadMin: Vector2 = .{ g.planeBounds.left * fsScale + pen.x, g.planeBounds.bottom * fsScale + pen.y };
        quadMax: Vector2 = .{ g.planeBounds.right * fsScale + pen.x, g.planeBounds.top * fsScale + pen.y };

        batch.verts[batch.vertIndex + 0] = Text_Vertex.{ position = xyz(multiply(tfMat, Vector4.{ quadMin.x, quadMin.y, 0.0, 1 })), uv = Vector2.{ uvMin.x, -uvMin.y }, color = color };
        batch.verts[batch.vertIndex + 1] = Text_Vertex.{ position = xyz(multiply(tfMat, Vector4.{ quadMax.x, quadMin.y, 0.0, 1 })), uv = Vector2.{ uvMax.x, -uvMin.y }, color = color };
        batch.verts[batch.vertIndex + 2] = Text_Vertex.{ position = xyz(multiply(tfMat, Vector4.{ quadMax.x, quadMax.y, 0.0, 1 })), uv = Vector2.{ uvMax.x, -uvMax.y }, color = color };
        batch.verts[batch.vertIndex + 3] = Text_Vertex.{ position = xyz(multiply(tfMat, Vector4.{ quadMin.x, quadMax.y, 0.0, 1 })), uv = Vector2.{ uvMin.x, -uvMax.y }, color = color };
        batch.indexIndex += 6;
        batch.vertIndex += 4;

        KERNING_OFFSET :: 0;
        pen.x += (g.advance + KERNING_OFFSET) * fsScale;
    }
}

flush_text_batches :: (using renderer: *Renderer)
{
    currentMaterial = null;
    glUseProgram(defaultFontShader.asset.shader.programId);
    glBindTextureUnit(1, defaultFont.asset.atlas.asset.texture.id);
    
    tf: Transform;
    update_constants_ubo(renderer, *tf);

    if worldText.indexIndex > 0
        text_batch_flush(renderer, *renderer.worldText);

    if screenspaceText.indexIndex > 0
    {
        oldCam := camera;
        set_camera(renderer, null); // Set camera to null so that the text is rendered in screen space.
        glDisable(GL_DEPTH_TEST);
        update_constants_ubo(renderer, *tf);
        text_batch_flush(renderer, *renderer.screenspaceText);
        glEnable(GL_DEPTH_TEST);
        set_camera(renderer, oldCam);
    }
}

draw_text :: (using renderer: *Renderer, text: string, tf: *Transform, font: *FontAsset, color: Vector4)
{
    text_batch_add_text(*renderer.worldText, text, tf, font, color);
}

euler_to_quaternion :: (euler: Vector3) -> Quaternion
{
    ang := euler;
    ang.x = DegToRad(euler.x);
    ang.y = DegToRad(euler.y);
    ang.z = DegToRad(euler.z);

    half_pitch := ang.x * 0.5;
    half_yaw   := ang.y * 0.5;
    half_roll  := ang.z * 0.5;

    cos_pitch := cos(half_pitch);
    sin_pitch := sin(half_pitch);
    cos_yaw := cos(half_yaw);
    sin_yaw := sin(half_yaw);
    cos_roll := cos(half_roll);
    sin_roll := sin(half_roll);

    q: Quaternion = ---;
    q.w = cos_roll * cos_pitch * cos_yaw + sin_roll * sin_pitch * sin_yaw;
    q.x = cos_roll * sin_pitch * cos_yaw - sin_roll * cos_pitch * sin_yaw;
    q.y = cos_roll * cos_pitch * sin_yaw + sin_roll * sin_pitch * cos_yaw;
    q.z = sin_roll * cos_pitch * cos_yaw - cos_roll * sin_pitch * sin_yaw;

    return q;
}

quaternion_to_euler :: (q: Quaternion) -> Vector3
{
    euler: Vector3;
    sin_yaw := 2 * (q.w*q.y - q.z*q.x);

    if sin_yaw > 0.9999 || sin_yaw < -0.9999
    {
        // Gimbal lock: pitch and roll share an axis, so put it all in pitch.
        side: float = 1;
        if sin_yaw < 0  side = -1;

        euler.x = 2 * atan2(q.x, q.w);
        euler.y = side * PI / 2;
        euler.z = 0;
    }
    else
    {
        euler.x = atan2(2 * (q.w*q.x + q.y*q.z), 1 - 2 * (q.x*q.x + q.y*q.y));
        euler.y = asin(sin_yaw);
        euler.z = atan2(2 * (q.w*q.z + q.x*q.y), 1 - 2 * (q.y*q.y + q.z*q.z));
    }

    euler.x = RadToDeg(euler.x);
    euler.y = RadToDeg(euler.y);
    euler.z = RadToDeg(euler.z);
    return euler;
}

// Copied from glm: 
// https://github.com/g-truc/glm/blob/6f14f4792a0cde5d0cf2c910506724d61cb95834/glm/gtx/euler_angles.inl#L605
euler_to_rotation_matrix :: (euler: Vector3) -> Matrix4
{
    radEuler := DegToRad(euler);

    out: Matrix4;

    cosYaw   := cos(radEuler.y);
    sinYaw   := sin(radEuler.y);
    cosPitch := cos(radEuler.x);
    sinPitch := sin(radEuler.x);
    cosRoll  := cos(radEuler.z);
    sinRoll  := sin(radEuler.z);

    out._11 = cosYaw * cosRoll + sinYaw * sinPitch * sinRoll;
    out._21 = cosPitch * sinRoll;
    out._31 = -sinYaw * cosRoll + cosYaw * sinPitch * sinRoll;
    out._41 = 0.0;
    out._12 = -cosYaw * sinRoll + sinYaw * sinPitch * cosRoll;
    out._22 = cosPitch * cosRoll;
    out._32 = sinYaw * sinRoll + cosYaw * sinPitch * cosRoll;
    out._42 = 0.0;
    out._13 = sinYaw * cosPitch;
    out._23 = -sinPitch;
    out._33 = cosYaw * cosPitch;
    out._43 = 0.0;
    out._14 = 0.0;
    out._24 = 0.0;
    out._34 = 0.0;
    out._44 = 1.0;

    return out;
}

transformation_matrix_from_transform :: (transform: *Transform) -> Matrix4
{
    translation := make_translation_matrix4(transform.position);
    rotation    := euler_to_rotation_matrix(transform.rotation);
    scale       := make_scale_matrix4(transform.scale);
    
    return translation * rotation * scale;
}

view_matrix_from_camera :: (using camera: *Camera, $Translate: bool = true) -> Matrix4
{
    view := Matrix4_Identity;
    view = rotate(view, conjugate(euler_to_quaternion(camera.rotation)));
    #if (Translate)
        view = translate(view, -camera.position);
    return view;
}

projection_matrix_from_camera :: (using camera: *Camera, game: *Game) -> Matrix4
{
    aspect := ifx game then cast(float) game.windowWidth / game.windowHeight else 16.0 / 9.0;
    return make_projection_matrix(DegToRad(camera.verticalFov), aspect, camera.nearPlane, camera.farPlane, 0.0, 0.0, false);
}

LOG_SECTION_RENDER := Log_Section.{name = "Render"};

#scope_file

using gl;

#import "Basic";
#import "Color_Interpolation";
#import "GL"(ENABLE_ALL_EXTENSIONS = true);
#import "jai-sdl3";
#import "Math";
