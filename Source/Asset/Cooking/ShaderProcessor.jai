Shader_Processor_State :: struct
{
    slangSession: *IGlobalSession;
}

shader_processor_init :: () -> *void
{
    state := New(Shader_Processor_State);

    // Init slang before we start cooking.
    // This takes like, 50ms btw!
    slang_createGlobalSession(SLANG_API_VERSION, *state.slangSession);

    return state;
}

shader_processor_free :: (state: *void) -> bool
{
    shaderState := cast(*Shader_Processor_State) state;

    ISlangUnknown_release(shaderState.slangSession);
    free(state);

    return true;
}

shader_processor_cook :: (cookerState: *void, info: *Asset_Cook_Info) -> success: bool
{
    state := cast(*Shader_Processor_State) cookerState;
    outWithExtension := path_ensure_extension(info.outPath, SHADER_FORMAT);

    useSpirV := true;
    if info.hasMeta
    {
        if info.meta.type != .OBJECT
        {
            array_add(*info.errors, "Meta file is not an object");
            return false;
        }
        
        found, typeValue := table_find(info.meta.object, "ignore");
        if found
        {
            if typeValue.type != .BOOLEAN
            {
                array_add(*info.errors, "Meta file for shader has an 'ignore' field that is not a boolean");
                return false;
            }

            if typeValue.boolean
                return true;
        }

        found, typeValue = table_find(info.meta.object, "spirv");
        if found
        {
            if typeValue.type != .BOOLEAN
            {
                array_add(*info.errors, "Meta file for shader has an 'spirv' field that is not a boolean");
                return false;
            }

            useSpirV = typeValue.boolean;
        }
    }

    shaderFile: Shader_File;
    shaderFile.isSpirV = useSpirV;

    targetDesc: TargetDesc;
    targetDesc.format  = ifx useSpirV then .SLANG_SPIRV else .GLSL;
    targetDesc.profile = IGlobalSession_findProfile(state.slangSession, temp_c_string("glsl_460"));
    
    sessionDesc: SessionDesc;
    sessionDesc.targets         = *targetDesc;
    sessionDesc.targetCount     = 1;

    SHADER_SEARCH_PATH          :: "Content/Shaders";
    searchPath                  := SHADER_SEARCH_PATH;
    sessionDesc.searchPaths     = *searchPath.data; // Static strings are null-terminated.
    sessionDesc.searchPathCount = 1;

    // List of compiler options here:
    // https://docs.shader-slang.org/en/latest/external/slang/docs/user-guide/08-compiling.html#compiler-options
    options: [..]CompilerOptionEntry;
    defer array_free(options);
    if useSpirV
    {
        array_add(*options, .{ .EmitSpirvDirectly,       .{ .Int, 1, 0, null, null } });
        array_add(*options, .{ .VulkanUseEntryPointName, .{ .Int, 1, 0, null, null } });
    }
    array_add(*options, .{ .MatrixLayoutColumn, .{ .Int, 1, 0, null, null } });
    array_add(*options, .{ .MatrixLayoutRow,    .{ .Int, 0, 0, null, null } });
    sessionDesc.compilerOptionEntries    = options.data;
    sessionDesc.compilerOptionEntryCount = xx options.count;

    session: *ISession;
    result := IGlobalSession_createSession(state.slangSession, *sessionDesc, *session);
    if result < 0
    {
        array_add(*info.errors, tprint("Failed to create slang session: %", to_string(slang_getLastInternalErrorMessage())));
        return false;
    }

    moduleDiag: *IBlob;
    module := ISession_loadModule(session, to_c_string(info.inPath), *moduleDiag);
    if moduleDiag != null
    {
        if module != null
            array_add(*info.warnings, tprint("Slang emitted diagnostics: %", to_string(ISlangBlob_getBufferPointer(moduleDiag))));
        else
        {
            array_add(*info.errors, tprint("Failed to load slang module: %", to_string(ISlangBlob_getBufferPointer(moduleDiag))));
            return false;
        }
    }

    components: [..]*IComponentType;
    array_add(*components, module);

    entryCount := IModule_getDefinedEntryPointCount(module);
    for 0 .. entryCount - 1
    {
        entryPoint: *IEntryPoint;
        IModule_getDefinedEntryPoint(module, it, *entryPoint);

        epLayout := IComponentType_getLayout(entryPoint);
        epReflection := spReflection_getEntryPointByIndex(xx epLayout, 0);

        array_add(*shaderFile.stages, .{
            stage = spReflectionEntryPoint_getStage(epReflection),
            entryPoint = to_string(spReflectionEntryPoint_getName(epReflection))
        });

        array_add(*components, entryPoint);
    }

    composedProgram: *IComponentType;
    composeDiag: *IBlob;
    result = ISession_createCompositeComponentType(session, components.data, components.count, *composedProgram, *composeDiag);
    if SLANG_FAILED(result)
    {
        if result >= 0
            array_add(*info.warnings, tprint("Slang emitted diagnostics: %", to_string(ISlangBlob_getBufferPointer(composeDiag))));
        else
        {
            array_add(*info.errors, tprint("Failed to compose shader: %", to_string(ISlangBlob_getBufferPointer(composeDiag))));
            return false;
        }
    }

    linkedProgram: *IComponentType;
    linkDiag: *IBlob;
    result = IComponentType_link(composedProgram, *linkedProgram, *linkDiag);
    if SLANG_FAILED(result)
    {
        if result >= 0
            array_add(*info.warnings, tprint("Slang emitted diagnostics: %", to_string(ISlangBlob_getBufferPointer(linkDiag))));
        else
        {
            array_add(*info.errors, tprint("Failed to link shader: %", to_string(ISlangBlob_getBufferPointer(linkDiag))));
            return false;
        }
    }

    for *shaderFile.stages
    {
        stageBlob: *IBlob;
        stageDiag: *IBlob;

        result = IComponentType_getEntryPointCode(linkedProgram, it_index, 0, *stageBlob, *stageDiag);

        if SLANG_FAILED(result)
        {
            if result >= 0
                array_add(*info.warnings, tprint("Slang emitted diagnostics: %", to_string(ISlangBlob_getBufferPointer(stageDiag))));
            else
            {
                array_add(*info.errors, tprint("Failed to get output code from shader stage %: %", it.stage, to_string(ISlangBlob_getBufferPointer(stageDiag))));
                return false;
            }
        }

        it.data.data  = cast(*u8) ISlangBlob_getBufferPointer(stageBlob);
        it.data.count = cast(s64) ISlangBlob_getBufferSize(stageBlob);
    }

    write_shader_file(outWithExtension, shaderFile);

    // mware(@todo): We should clean up everything... but it's a compile phase, so it doesn't matter too much.

    return true;
}

SHADER_FORMAT :: "tsh";

#scope_file

#import "slang-jai";
