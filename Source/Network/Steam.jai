steamMatchmaking: *ISteamMatchmaking;
steamUtils:       *ISteamUtils;

steam_init :: () -> bool
{
    error: SteamErrMsg;
    result := SteamAPI_InitFlat(*error);
    if result != .OK
    {
        log_network_error_box("Failed to initialize Steam API: %", to_string(error.data));
        return false;
    }

    steamMatchmaking = SteamAPI_SteamMatchmaking_v009();
    steamUtils       = SteamAPI_SteamUtils_v010();

    log_network("Hello, %! Welcome to TREMBLE.", steam_get_persona_name());

    return true;
}

steam_shutdown :: ()
{
    if g_CurrentLobby.lobbyID != 0
        lobby_leave(g_CurrentLobby.lobbyID);

    g_LobbyCreationCall = 0;

    steamMatchmaking = null;
    steamUtils       = null;

    SteamAPI_Shutdown();
}

steam_get_persona_name :: () -> name: string
{
    return to_string(SteamAPI_ISteamFriends_GetPersonaName(SteamAPI_SteamFriends_v017()));
}

steam_update :: ()
{
    if g_LobbyCreationCall != 0
    {
        failed: bool;
        if SteamAPI_ISteamUtils_IsAPICallCompleted(steamUtils, g_LobbyCreationCall, *failed)
        {
            defer g_LobbyCreationCall = 0;

            if failed
            {
                reason := SteamAPI_ISteamUtils_GetAPICallFailureReason(steamUtils, g_LobbyCreationCall);
                log_network_error_box("Failed to create lobby: %", reason);
                return;
            }

            result: LobbyCreated_t;
            success := SteamAPI_ISteamUtils_GetAPICallResult(
                steamUtils, 
                g_LobbyCreationCall, 
                *result, 
                size_of(LobbyCreated_t), 
                LobbyCreated_t.k_iCallback,
                *failed);
            
            if !success || failed || result.m_eResult != .k_EResultOK
            {
                log_network_error_box("Failed to create lobby: %.", ifx failed then "Steam API call failed." else tprint("%", result.m_eResult));
                return;
            }

            g_CurrentLobby.isHost = true;
            g_CurrentLobby.lobbyID = result.m_ulSteamIDLobby;

            name := tprint("%'s TREMBLE lobby\0", steam_get_persona_name());
            success = SteamAPI_ISteamMatchmaking_SetLobbyData(steamMatchmaking, g_CurrentLobby.lobbyID, "name", name.data);
            if !success
                log_network_error_box("Failed to set lobby name: Steam API call failed.");
            SteamAPI_ISteamMatchmaking_SetLobbyData(steamMatchmaking, g_CurrentLobby.lobbyID, "tremble", "yes!");
            if !success
                log_network_error_box("Failed to set lobby data: Steam API call failed.");

            log_network("Successfully created lobby with ID %.", g_CurrentLobby.lobbyID);
        }
    }

    if g_LobbyFindCall != 0
    {
        failed: bool;
        if SteamAPI_ISteamUtils_IsAPICallCompleted(steamUtils, g_LobbyFindCall, *failed)
        {
            defer g_LobbyFindCall = 0;

            if failed
            {
                reason := SteamAPI_ISteamUtils_GetAPICallFailureReason(steamUtils, g_LobbyFindCall);
                log_network_error_box("Failed to find lobby: %", reason);
                return;
            }

            result: LobbyMatchList_t;
            success := SteamAPI_ISteamUtils_GetAPICallResult(
                steamUtils, 
                g_LobbyFindCall, 
                *result, 
                size_of(LobbyMatchList_t), 
                LobbyMatchList_t.k_iCallback,
                *failed);
            
            if !success || failed
            {
                log_network_error_box("Failed to find lobby: Steam API call failed.");
                return;
            }

            if result.m_nLobbiesMatching == 0
            {
                log_network("No lobbies found.");
                return;
            }

            log_network("Found % lobbies; joining the first one.", result.m_nLobbiesMatching);

            lobbyID := SteamAPI_ISteamMatchmaking_GetLobbyByIndex(steamMatchmaking, 0);
            if lobbyID == 0
            {
                log_network_error_box("Failed to get lobby ID.");
                return;
            }

            lobby_join(lobbyID);
        }
    }
}

lobby_create :: (friendsOnly: bool, maxPlayers: s32)
{
    if g_LobbyCreationCall != 0
    {
        log_network_error("Failed to create lobby: A lobby is already being created.");
        return;
    }

    if g_CurrentLobby.lobbyID != 0
        lobby_leave(g_CurrentLobby.lobbyID);

    g_LobbyCreationCall = SteamAPI_ISteamMatchmaking_CreateLobby(steamMatchmaking, ifx friendsOnly then .ELobbyTypeFriendsOnly else .ELobbyTypePublic, maxPlayers);
    if g_LobbyCreationCall == 0
        log_network_error_box("Failed to create lobby: Steam API call failed.");
    else
        log_network("Creating lobby; %, max players: %", ifx friendsOnly then "friends Only" else "public", maxPlayers);
}

// Find the first tremble lobby.
lobby_join_first :: ()
{
    if (g_CurrentLobby.lobbyID != 0)
        lobby_leave(g_CurrentLobby.lobbyID);

    SteamAPI_ISteamMatchmaking_AddRequestLobbyListStringFilter(steamMatchmaking, "tremble", "yes!", .k_ELobbyComparisonEqual);
    SteamAPI_ISteamMatchmaking_AddRequestLobbyListFilterSlotsAvailable(steamMatchmaking, 1);
    g_LobbyFindCall = SteamAPI_ISteamMatchmaking_RequestLobbyList(steamMatchmaking);
}

lobby_join :: (lobbyID: u64)
{
    if g_CurrentLobby.lobbyID != 0
        lobby_leave(g_CurrentLobby.lobbyID);

    success := SteamAPI_ISteamMatchmaking_JoinLobby(steamMatchmaking, lobbyID);
    if !success
        log_network_error_box("Failed to join lobby with ID %: Steam API call failed.", lobbyID);
    else
        log_network("Joining lobby with ID %.", lobbyID);

    g_CurrentLobby.isHost = false;
    g_CurrentLobby.lobbyID = lobbyID;

    name       := SteamAPI_ISteamMatchmaking_GetLobbyData(steamMatchmaking, lobbyID, "name");
    players    := SteamAPI_ISteamMatchmaking_GetNumLobbyMembers(steamMatchmaking, lobbyID);
    maxPlayers := SteamAPI_ISteamMatchmaking_GetLobbyMemberLimit(steamMatchmaking, lobbyID);
    log_network("Joined lobby \"%\", players %/%.", to_string(name), players, maxPlayers);
}

lobby_leave :: (lobbyID: u64)
{
    log_network("Leaving lobby with ID %.", lobbyID);
    SteamAPI_ISteamMatchmaking_LeaveLobby(steamMatchmaking, lobbyID);
    g_CurrentLobby = .{};
}

#scope_file

g_LobbyCreationCall: SteamAPICall_t;
g_LobbyFindCall:     SteamAPICall_t;

#import "Basic";
#import "JaiSteamworks";
