texture_processor_cook :: (state: *void, info: *Asset_Cook_Info) -> success: bool
{
    isImage := false;
    if info.hasMeta
    {
        if info.meta.type != .OBJECT
        {
            array_add(*info.errors, tprint("Meta file for texture '%' is not an object", info.inPath));
            return false;
        }

        found, typeValue := table_find(info.meta.object, "image");
        if found
        {
            if typeValue.type != .BOOLEAN
            {
                array_add(*info.errors, tprint("Meta file for texture '%' has an 'image' field that is not a boolean", info.inPath));
                return false;
            }

            isImage = typeValue.boolean;
        }
    }

    path := path_strip_filename(info.outPath);
    make_directory_if_it_does_not_exist(path, true);

    outWithExtension := path_ensure_extension(info.outPath, ifx isImage then IMAGE_FORMAT else TEXTURE_FORMAT);
    if !copy_file(info.inPath, outWithExtension)
    {
        array_add(*info.errors, tprint("Failed to copy texture '%' to '%'", info.inPath, outWithExtension));
        return false;
    }

    return true;
}

TEXTURE_FORMAT :: "ttex";
IMAGE_FORMAT   :: "timg";

#scope_file

#import "jaison";
#import "stb_image";
#import "stb_image_write";
