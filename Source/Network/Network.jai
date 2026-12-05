Lobby_Member :: struct
{
    name: string;
    steamID: u64;
    identity: SteamNetworkingIdentity;
}

Lobby :: struct
{
    isHost:  bool;
    lobbyID: u64;
    host:    Lobby_Member;
    members: [..]Lobby_Member;
}

g_CurrentLobby: Lobby;
g_LocalMember:  Lobby_Member;

init_network :: () -> bool
{
    if !steam_init()
        return false;

    g_LocalMember = steam_id_to_lobby_member(g_LocalSteamID);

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

    lobby_reset(*g_CurrentLobby);
}

lobby_reset :: (lobby: *Lobby)
{
    array_free(lobby.members);
    lobby.* = .{};
}

LOG_SECTION_NETWORK := Log_Section.{name = "Network"};

#scope_file

#import "Basic";
