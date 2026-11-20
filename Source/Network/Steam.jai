init_steam :: () -> bool
{
    error: SteamErrMsg;
    result := SteamAPI_InitFlat(*error);
    if result != .OK
    {
        log_network_error_box("Failed to initialize Steam API: %", to_string(error.data));
        return false;
    }

    name := to_string(SteamAPI_ISteamFriends_GetPersonaName(SteamAPI_SteamFriends_v017()));
    log_network("Hello, %! Welcome to TREMBLE.", name);

    return true;
}

shutdown_steam :: ()
{
    SteamAPI_Shutdown();
}

#scope_file

#import "JaiSteamworks";
