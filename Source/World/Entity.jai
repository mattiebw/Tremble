Entity :: #type,distinct u32;

Transform :: struct
{
    position: Vector3;
    rotation: Vector3;
    scale:    Vector3;
}

GetEntityID :: (ent: Entity) -> u32 #expand 
{
    return cast(u32) ent & 0xFFFFF;
}

GetEntityVersion :: (ent: Entity) -> u32 #expand 
{
    return cast(u32) ent >> 20;
}

#scope_file

#import "Basic";
