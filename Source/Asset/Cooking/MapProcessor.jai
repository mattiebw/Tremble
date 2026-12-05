Map_File :: struct
{
    entities: [..]Map_File_Entity;
}

Map_File_Entity :: struct
{
    properties: [..]Map_Entity_Property;
    brushes:    [..]Map_File_Brush;
    materials:  [..]string;
}

Map_File_Brush :: struct
{
    faces: [..]Map_File_Brush_Face;
    polys: [..]Map_Conversion_Poly; // Used for mesh generation
}

Map_File_Brush_Face :: struct
{
    plane:   [3]Vector3;
    texName: string;
    uAxis:   Vector4;
    vAxis:   Vector4;
    rot:     float;
    xScale:  float = 1;
    yScale:  float = 1;

    // Used for mesh generation
    normal:   Vector3;
    distance: float;
}

Map_Conversion_Poly :: struct
{
    vertices: [..]Map_Conversion_Poly_Vertex;
    normal:   Vector3;
    center:   Vector3;
    material: string;
}

Map_Conversion_Poly_Vertex :: struct
{
    position: Vector3;
    uv:       Vector2;
}

Brush_Parse_Stage :: enum u8
{
    PlaneA;
    PlaneB;
    PlaneC;
    TexName;
    UAxis;
    VAxis;
    Rot;
    XScale;
    YScale;
    Done;
}

map_file_free :: (file: *Map_File)
{
    for file.entities
    {
        for it.brushes
        {
            array_free(it.faces);
            array_free(it.polys);
        }
        array_free(it.brushes);
        array_free(it.properties);
    }
    array_free(file.entities);
}

map_file_find_entity_by_classname :: (file: *Map_File, classname: string) -> entity: *Map_File_Entity
{
    for *file.entities
    {
        for *prop: it.properties
        {
            if prop.key == "classname" && prop.value == classname
                return it;
        }
    }

    return null;
}

map_processor_cook :: (state: *void, info: *Asset_Cook_Info) -> success: bool
{
    data := read_entire_file(info.inPath);
    if !data
    {
        array_add(*info.errors, tprint("Failed to read map file '%'", info.inPath));
        return false;
    }
    origData := data;
    defer free(origData);

    file: Map_File;
    defer map_file_free(*file);

    success := parse_map_file(origData, *file, *info.errors);
    if !success
        return false;

    preprocess_brushes(*file);

    worldspawn := map_file_find_entity_by_classname(*file, "worldspawn");
    if !worldspawn
    {
        array_add(*info.errors, tprint("Map file '%' does not contain a worldspawn entity", info.inPath));
        return false;
    }

    asset: MapAsset;

    success = entity_brushes_to_verts(worldspawn);
    if !success
    {
        array_add(*info.errors, tprint("Failed to convert worldspawn brushes to meshes.", info.inPath));
        return false;
    }

    success = brushes_to_model(worldspawn.brushes, *worldspawn.materials, *asset.worldBrushes);
    if !success
    {
        array_add(*info.errors, tprint("Failed to convert worldspawn brushes to meshes.", info.inPath));
        return false;
    }

    for worldspawn.materials
        array_add(*asset.worldMaterials, .{id = HashAssetPathOr(tprint("Materials/World/%", it), "Materials/Default")});

    for *file.entities
    {
        entity := array_add(*asset.entities);
        entity.id = xx generate_entity_id(); // Assign a unique ID to the entity - we want this to be consistent across clients, so it's part of the map.
        found, classname := map_entity_get_property(it.properties, "classname");
        if !found
            entity.kind = 0; //Entity_Kind.Invalid;
        else
            entity.kind = xx EntityNameHash(classname);

        entity.properties = it.properties;
    }

    path := path_strip_filename(info.outPath);
    make_directory_if_it_does_not_exist(path, true);
    withExtension := path_ensure_extension(info.outPath, MAP_FORMAT);
    success = write_map_asset(*asset, withExtension);
    if !success
    {
        array_add(*info.errors, tprint("Failed to write map asset file '%'", withExtension));
        return false;
    }

    return true;
}

parse_map_file :: (origData: string, file: *Map_File, errors: *[..]string) -> success: bool
{
    data := origData;

    currentEntity: *Map_File_Entity;
    currentBrush:  *Map_File_Brush;

    inEntity := false;
    inBrush  := false;

    // mware(@note @robustness):
    // Here, we parse the map file into a Map_File structure.
    // This is a fairly simple parser, and only supports the Valve format.
    // It's fairly lenient though, and is resilient to various formatting variations.
    // That said, it's not bulletproof, especially in regards to detecting and rejecting invalid map files.
    // A notable case is incomplete face planes or U/V axes, which will be silently accepted.
    while data.count > 0
    {
        EatWhitespaceAndNewLines(*data);
        if data.count == 0
            break;

        if starts_with(data, "//")
        {
            EatUntilNewLine(*data);
            EatOneNewLine(*data);
            continue;
        }

        if starts_with(data, "{")
        {
            if !inEntity
            {
                inEntity = true;
                currentEntity = array_add(*file.entities);
                Advance(*data);
                continue;
            }
            else if !inBrush
            {
                inBrush = true;
                currentBrush = array_add(*currentEntity.brushes);
                Advance(*data);
                continue;
            }
            else
            {
                array_add(errors, tprint("Unexpected '{' in map file at char %", origData.count - data.count));
                return false;
            }
        }

        if starts_with(data, "}")
        {
            if inBrush
            {
                inBrush = false;
                currentBrush = null;
                Advance(*data);
                continue;
            }
            else if inEntity
            {
                inEntity = false;
                currentEntity = null;
                Advance(*data);
                continue;
            }
            else
            {
                array_add(errors, tprint("Unexpected '}' at char %", origData.count - data.count));
                return false;
            }
        }

        if inBrush
        {
            face := array_add(*currentBrush.faces);
            parseStage: Brush_Parse_Stage = .PlaneA;
            while parseStage != .Done
            {
                EatWhitespace(*data);

                if parseStage ==
                {
                    // These are all Vec3 values.
                    case .PlaneA; #through;
                    case .PlaneB; #through;
                    case .PlaneC;
                        out: Vector3;
                        
                        if !begins_with(data, "(")
                        {
                            array_add(errors, tprint("Expected '(' at char % for brush plane", origData.count - data.count));
                            return false;
                        }
                        
                        Advance(*data); // Advance opening paren for vector

                        EatWhitespace(*data);
                        x, _, data= := string_to_float(data);
                        EatWhitespace(*data);
                        y, _, data= := string_to_float(data);
                        EatWhitespace(*data);
                        z, _, data= := string_to_float(data);

                        EatWhitespace(*data);
                        if !begins_with(data, ")")
                        {
                            array_add(errors, tprint("Expected ')' at char % for brush plane", origData.count - data.count));
                            return false;
                        }

                        Advance(*data); // Advance closing paren for vector

                        face.plane[parseStage] = .{x, y, z};
                        parseStage += 1;
                        
                    // This is a string value.
                    case .TexName;
                        EatWhitespace(*data);
                        if begins_with(data, "\"")
                        {
                            Advance(*data); // Advance opening quote for texName
                            face.texName = get_string_until(*data, #char "\"", #char "\\", true);
                            Advance(*data); // Advance closing quote for texName
                        }
                        else
                        {
                            face.texName = get_string_until_whitespace(*data, true);
                        }
                        EatWhitespace(*data);
                        
                        parseStage += 1;

                    // These are all Vec4 values.
                    case .UAxis; #through;
                    case .VAxis;
                        out: Vector4;
                        
                        if !begins_with(data, "[")
                        {
                            array_add(errors, tprint("Expected '[' at char % for brush UV axis", origData.count - data.count));
                            return false;
                        }
                        
                        Advance(*data); // Advance opening bracket for vector

                        EatWhitespace(*data);
                        x, _, data= := string_to_float(data);
                        EatWhitespace(*data);
                        y, _, data= := string_to_float(data);
                        EatWhitespace(*data);
                        z, _, data= := string_to_float(data);
                        EatWhitespace(*data);
                        w, _, data= := string_to_float(data);

                        EatWhitespace(*data);
                        if !begins_with(data, "]")
                        {
                            array_add(errors, tprint("Expected ']' at char % for brush UV axis", origData.count - data.count));
                            return false;
                        }

                        Advance(*data); // Advance closing bracket for vector

                        if parseStage == .UAxis
                            face.uAxis = .{x, y, z, w};
                        else
                            face.vAxis = .{x, y, z, w};
                        parseStage += 1;

                    // These are all float values.
                    case .Rot;
                        EatWhitespace(*data);
                        val, _, data= := string_to_float(data);
                        face.rot = val;
                        parseStage += 1;

                    case .XScale;
                        EatWhitespace(*data);
                        val, _, data= := string_to_float(data);
                        face.xScale = val;
                        parseStage += 1;

                    case .YScale;
                        EatWhitespace(*data);
                        val, _, data= := string_to_float(data);
                        face.yScale = val;
                        parseStage += 1;
                };
            }

            // log("Parsed brush face: plane = (% % %), texName = %, uAxis = (% % % %), vAxis = (% % % %), rot = %, xScale = %, yScale = %",
            //     face.plane[0], face.plane[1], face.plane[2],
            //     face.texName,
            //     face.uAxis.x, face.uAxis.y, face.uAxis.z, face.uAxis.w,
            //     face.vAxis.x, face.vAxis.y, face.vAxis.z, face.vAxis.w,
            //     face.rot, face.xScale, face.yScale);

            continue;
        }
        else if inEntity
        {
            if starts_with(data, "\"")
            {
                Advance(*data); // Advance opening quote for key
                key := get_string_until(*data, #char "\"", #char "\\", true);
                Advance(*data); // Advance closing quote for key
                EatWhitespace(*data);
                if !starts_with(data, "\"")
                {
                    array_add(errors, tprint("Expected '\"' at char % for value of key '%'", origData.count - data.count, key));
                    return false;
                }
                Advance(*data); // Advance opening quote for value
                value := get_string_until(*data, #char "\"", #char "\\", true);
                Advance(*data); // Advance closing quote for value
                array_add(*currentEntity.properties, Map_Entity_Property.{key = key, value = value});
                // log("Parsed property: % = %", key, value);
                continue;
            }
            else
            {
                array_add(errors, tprint("Unexpected token at char % when parsing entity", origData.count - data.count));
                return false;
            }
        }

        array_add(errors, tprint("Unexpected token at char % when outside of an entity", origData.count - data.count));
        return false;
    }

    if inEntity
    {
        array_add(errors, tprint("Unexpected end of file at char %; %",
            origData.count - data.count, 
            ifx inBrush then "expected '}' to close brush" else "expected '}' to close entity"));
        return false;
    }

    return true;
}

CreatePlane :: (a: Vector3, b: Vector3, c: Vector3) -> (normal: Vector3, distance: float) #expand
{
    normal := normalize(cross(c - b, a - b));
    distance := dot(normal, a);
    return normal, distance;
}

preprocess_brushes :: (file: *Map_File)
{
    for *file.entities
    {
        for *brush: it.brushes
        {
            array_resize(*brush.polys, brush.faces.count);

            for *brush.faces
            {
                normal, distance := CreatePlane(it.plane[0], it.plane[1], it.plane[2]);
                normal = -normal;
                distance = -distance;
                it.normal = normal;
                it.distance = distance;
                brush.polys[it_index].normal = normal;
                brush.polys[it_index].material = it.texName;
            }
        }
    }
}

entity_brushes_to_verts :: (entity: *Map_File_Entity) -> success: bool
{
    for *entity.brushes
    {
        success := brush_to_verts(it);
        if !success
            return false;
    }

    return true;
}

compute_intersection :: (a: *Map_File_Brush_Face, b: *Map_File_Brush_Face, c: *Map_File_Brush_Face) -> (success: bool, intersection: Vector3)
{
    denominator := dot(a.normal, cross(b.normal, c.normal));
    if denominator == 0.0
        return false, .{0.0, 0.0, 0.0};

    intersection := a.distance * (cross(b.normal, c.normal)) 
                    + b.distance * (cross(c.normal, a.normal))
                    + c.distance * (cross(a.normal, b.normal));
    intersection /= denominator;
    return true, intersection;
}

brush_to_verts :: (brush: *Map_File_Brush) -> success: bool
{
    for i: 0..brush.faces.count - 3
    {
        for j: i..brush.faces.count - 2
        {
            if i == j
                continue;

            for k: j..brush.faces.count - 1
            {
                if k == i || k == j
                    continue;

                illegal := false;
                success, newVert := compute_intersection(*brush.faces[i], *brush.faces[j], *brush.faces[k]);
                if !success
                    continue;
                
                for l: 0..brush.faces.count - 1
                {
                    if (dot(brush.faces[l].normal, newVert) - brush.faces[l].distance) > 0.01
                    {
                        illegal = true;
                        break;
                    }
                }

                if illegal
                    continue;

                add_to_poly :: (poly: *Map_Conversion_Poly, newVert: Vector3, fromFace: *Map_File_Brush_Face)
                {
                    for poly.vertices
                    {
                        if distance_squared(it.position, newVert) < 0.0001
                            return;
                    }

                    outVert := array_add(*poly.vertices);
                    outVert.position = newVert;

                    uv: Vector2;
                    TEX_WIDTH, TEX_HEIGHT: float : 128; // mware(@todo): This should be the actual texture size.
                    uv.x = ((dot(newVert, xyz(fromFace.uAxis)) / TEX_WIDTH)  / fromFace.xScale) + (fromFace.uAxis.w / TEX_WIDTH);
                    uv.y = ((dot(newVert, xyz(fromFace.vAxis)) / TEX_HEIGHT) / fromFace.yScale) + (fromFace.vAxis.w / TEX_HEIGHT);
                    outVert.uv = uv;
                }

                add_to_poly(*brush.polys[i], newVert, *brush.faces[i]);
                add_to_poly(*brush.polys[j], newVert, *brush.faces[j]);
                add_to_poly(*brush.polys[k], newVert, *brush.faces[k]);
            }
        }
    }

    return true;
}

brushes_to_model :: (brushes: [..]Map_File_Brush, materials: *[..]string, model: *Model) -> success: bool
{
    for *brushes
    {
        obj := array_add(*model.objects);

        for *poly: it.polys
        {
            if poly.vertices.count < 3
            {
                log_core_error("Brush poly has less than 3 vertices; skipping.");
                continue;
            }

            found, matIndex := array_find(materials.*, poly.material);
            mesh: *Object;
            if !found
            {
                matIndex = xx materials.count;
                array_add(materials, poly.material);
                mesh = array_add(*model.meshes);
                mesh.materialIndex = xx matIndex;
            }
            else
                mesh = *model.meshes[matIndex];

            poly.center = .{0.0, 0.0, 0.0};
            for poly.vertices
                poly.center += it.position;
            poly.center.x /= poly.vertices.count;
            poly.center.y /= poly.vertices.count;
            poly.center.z /= poly.vertices.count;

            for 0..(poly.vertices.count - 3)
            {
                dirToCenter := normalize(poly.vertices[it].position - poly.center);
                planeNormal, planeDistance := CreatePlane(poly.vertices[it].position, poly.center, poly.center + poly.normal);

                smallestAngle: float64 = -1;
                smallest: s32 = -1;

                for j: it+1..(poly.vertices.count - 1)
                {
                    jPos := poly.vertices[j].position;
                    dist := dot(planeNormal, jPos) - planeDistance;
                    if dist < 0.001
                        continue;
                    jDirToCenter := normalize(jPos - poly.center);
                    angle := dot(dirToCenter, jDirToCenter);

                    if smallest == -1 || angle > smallestAngle
                    {
                        smallestAngle = angle;
                        smallest = xx j;
                    }
                }

                if smallest == -1
                {
                    log_core_error("Failed to find a valid vertex for triangulation of brush poly at vertex %/%.", it, poly.vertices.count);
                    return false;
                }

                swap(*poly.vertices[it+1], *poly.vertices[smallest]);
            }

            // Verts are sorted, but we might need to reverse them.
            _, norm := poly_compute_normal(poly);
            if dot(norm, poly.normal) < 0.0
                reverse_array(*poly.vertices);

            baseIdx := obj.vertices.count;
            baseIdxMesh := mesh.vertices.count;

            for poly.vertices
            {
                outVert := array_add(*obj.vertices);
                outVert.position = MapCoordToTrembleCoord(it.position);
                outVert.normal   = poly.normal;
                outVert.uv       = it.uv;
                
                meshVert := array_add(*mesh.vertices);
                meshVert.position = MapCoordToTrembleCoord(it.position);
                meshVert.normal   = poly.normal;
                meshVert.uv       = it.uv;
            }

            for i: 0..(poly.vertices.count - 3)
            {
                array_add(*obj.indices, xx (baseIdx));
                array_add(*obj.indices, xx (baseIdx + i + 1));
                array_add(*obj.indices, xx (baseIdx + i + 2));
                array_add(*mesh.indices, xx (baseIdxMesh));
                array_add(*mesh.indices, xx (baseIdxMesh + i + 1));
                array_add(*mesh.indices, xx (baseIdxMesh + i + 2));
            }
        }
    }

    return true;
}

poly_compute_normal :: (poly: *Map_Conversion_Poly) -> success: bool, normal: Vector3
{
    norm: Vector3;
    centerOfMass: Vector3;
    magnitude: float64;
    i, j: s32;

    if poly.vertices.count < 3
        return false, .{0.0, 0.0, 0.0};

    for *poly.vertices
    {
        j = xx (it_index + 1);
        if j >= poly.vertices.count
            j = 0;
        norm.x += (it.position.y - poly.vertices[j].position.y) * (it.position.z + poly.vertices[j].position.z);
        norm.y += (it.position.z - poly.vertices[j].position.z) * (it.position.x + poly.vertices[j].position.x);
        norm.z += (it.position.x - poly.vertices[j].position.x) * (it.position.y + poly.vertices[j].position.y);
        centerOfMass += it.position;
    }

    if abs(norm.x) < 0.0001 && abs(norm.y) < 0.0001 && abs(norm.z) < 0.0001
        return false, .{0.0, 0.0, 0.0};

    magnitude = sqrt(norm.x * norm.x + norm.y * norm.y + norm.z * norm.z);

    if magnitude < 0.0001
        return false, .{0.0, 0.0, 0.0};

    norm         /= cast(float) magnitude;
    centerOfMass /= cast(float) poly.vertices.count;

    return true, norm;
}

MAP_FORMAT :: "tmap";

#scope_file

#import "Basic";
#import "Utility";
#import "Hash";
#import "Hash_Table";
#import "Math";
#import "Random";
