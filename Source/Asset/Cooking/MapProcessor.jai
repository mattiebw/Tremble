Map_File :: struct
{
    entities: [..]Map_File_Entity;
}

Map_File_Entity :: struct
{
    properties: Table(string, string);
    brushes:    [..]Map_File_Brush;
}

Map_File_Brush :: struct
{
    faces: [..]Map_File_Brush_Face;
}

Map_File_Brush_Face :: struct
{
    plane:   [3]Vector3;
    texName: string;
    uAxis:   Vector4;
    vAxis:   Vector4;
    rot:     float;
    xScale:  float;
    yScale:  float;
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

free_map_file :: (file: *Map_File)
{
    for file.entities
    {
        for it.brushes
        {
            array_free(it.faces);
        }
        array_free(it.brushes);
    }
    array_free(file.entities);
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

    file:          Map_File;
    currentEntity: *Map_File_Entity;
    currentBrush:  *Map_File_Brush;

    inEntity := false;
    inBrush  := false;

    defer free_map_file(*file);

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
                array_add(*info.errors, tprint("Unexpected '{' in map file '%' at char %", info.inPath, origData.count - data.count));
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
                array_add(*info.errors, tprint("Unexpected '}' in map file '%' at char %", info.inPath, origData.count - data.count));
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
                            array_add(*info.errors, tprint("Expected '(' in map file '%' at char % for brush plane", info.inPath, origData.count - data.count));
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
                            array_add(*info.errors, tprint("Expected ')' in map file '%' at char % for brush plane", info.inPath, origData.count - data.count));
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
                            array_add(*info.errors, tprint("Expected '[' in map file '%' at char % for brush UV axis", info.inPath, origData.count - data.count));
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
                            array_add(*info.errors, tprint("Expected ']' in map file '%' at char % for brush UV axis", info.inPath, origData.count - data.count));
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
                    array_add(*info.errors, tprint("Expected '\"' in map file '%' at char % for value of key '%'", info.inPath, origData.count - data.count, key));
                    return false;
                }
                Advance(*data); // Advance opening quote for value
                value := get_string_until(*data, #char "\"", #char "\\", true);
                Advance(*data); // Advance closing quote for value
                table_add(*currentEntity.properties, key, value);
                // log("Parsed property: % = %", key, value);
                continue;
            }
            else
            {
                array_add(*info.errors, tprint("Unexpected token in map file '%' at char % when parsing entity", info.inPath, origData.count - data.count));
                return false;
            }
        }

        array_add(*info.errors, tprint("Unexpected token in map file '%' at char % when outside of an entity", info.inPath, origData.count - data.count));
        return false;
    }

    if inEntity
    {
        array_add(*info.errors, tprint("Unexpected end of file in map file '%' at char %; %", 
            info.inPath,
            origData.count - data.count, 
            ifx inBrush then "expected '}' to close brush" else "expected '}' to close entity"));
        return false;
    }

    return true;
}

#scope_file

#import "Basic";
#import "Utility";
#import "Hash_Table";
