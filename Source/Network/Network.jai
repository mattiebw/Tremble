Server :: struct
{

}

Connection :: struct
{
    
}

Lobby :: struct
{
    isHost: bool;
    lobbyID: u64;
}

g_CurrentLobby: Lobby;

init_network :: () -> bool
{
    if !steam_init()
        return false;

    log_network("Network initialized successfully.");
    return true;
}

network_update :: ()
{
    steam_update();
}

shutdown_network :: ()
{
    steam_shutdown();

    g_CurrentLobby = .{};
}

LOG_SECTION_NETWORK := Log_Section.{name = "Network"};

#scope_file

#import "Basic";
