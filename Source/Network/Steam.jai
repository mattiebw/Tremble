steamMatchmaking: *ISteamMatchmaking;
steamUtils:       *ISteamUtils;
steamUser:        *ISteamUser;

steam_init :: () -> bool
{
    error: SteamErrMsg;
    result := SteamAPI_InitFlat(*error);
    if result != .OK
    {
        log_network_error_box("Failed to initialize Steam API: %", to_string(error.data));
        return false;
    }

    SteamAPI_ManualDispatch_Init();

    steamMatchmaking = SteamAPI_SteamMatchmaking_v009();
    steamUtils       = SteamAPI_SteamUtils_v010();
    steamUser        = SteamAPI_SteamUser_v023();

    log_network("Hello, %! Welcome to TREMBLE.", steam_get_persona_name());

    return true;
}

steam_shutdown :: ()
{
    if g_CurrentLobby.lobbyID != 0
        lobby_leave();
    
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
    pipe := SteamAPI_GetHSteamPipe();
    SteamAPI_ManualDispatch_RunFrame(pipe);

    msg: CallbackMsg_t;
    while SteamAPI_ManualDispatch_GetNextCallback(pipe, *msg)
    {
        defer SteamAPI_ManualDispatch_FreeLastCallback(pipe);
            
        if msg.m_iCallback ==
        {
            case LobbyCreated_t.k_iCallback;
                create := cast(*LobbyCreated_t) msg.m_pubParam;

                if create.m_eResult != xx EResult.k_EResultOK
                {
                    log_network_error_box("Failed to create lobby: %", create.m_eResult);
                    continue;
                }

                owner := SteamAPI_ISteamMatchmaking_GetLobbyOwner(steamMatchmaking, create.m_ulSteamIDLobby);
                me    := SteamAPI_ISteamUser_GetSteamID(steamUser);
                g_CurrentLobby.isHost  = owner == me;
                g_CurrentLobby.lobbyID = create.m_ulSteamIDLobby;

                name := tprint("%'s TREMBLE lobby\0", steam_get_persona_name());
                success := SteamAPI_ISteamMatchmaking_SetLobbyData(steamMatchmaking, g_CurrentLobby.lobbyID, "name", name.data);
                if !success
                    log_network_error_box("Failed to set lobby name: Steam API call failed.");
                success = SteamAPI_ISteamMatchmaking_SetLobbyData(steamMatchmaking, g_CurrentLobby.lobbyID, "tremble", "yes!");
                if !success
                    log_network_error_box("Failed to set lobby data: Steam API call failed.");

                log_network("Successfully created lobby with ID %.", g_CurrentLobby.lobbyID);

            case LobbyMatchList_t.k_iCallback;
                matchList := cast(*LobbyMatchList_t) msg.m_pubParam;

                if matchList.m_nLobbiesMatching == 0
                {
                    log_network("No lobbies found.");
                    continue;
                }

                log_network("Found % lobbies; joining the first one.", matchList.m_nLobbiesMatching);

                lobbyID := SteamAPI_ISteamMatchmaking_GetLobbyByIndex(steamMatchmaking, 0);
                if lobbyID == 0
                {
                    log_network_error_box("Failed to get lobby ID.");
                    continue;
                }

                lobby_join(lobbyID);

            case LobbyChatUpdate_t.k_iCallback;
                log("lobby chat update callback received.");
                update := cast(*LobbyChatUpdate_t) msg.m_pubParam;
                if update.m_ulSteamIDLobby == g_CurrentLobby.lobbyID
                {
                    log("Player %: %", member_state_change_to_string(xx update.m_rgfChatMemberStateChange), update.m_ulSteamIDUserChanged);
                }
            case LobbyEnter_t.k_iCallback;
                enter := cast(*LobbyEnter_t) msg.m_pubParam;

                if enter.m_EChatRoomEnterResponse != xx EChatRoomEnterResponse.EChatRoomEnterResponseSuccess
                {
                    log_network_error_box("Failed to join lobby with ID %: %", enter.m_ulSteamIDLobby, enter.m_EChatRoomEnterResponse);
                    continue;
                }

                g_CurrentLobby.isHost = false;
                g_CurrentLobby.lobbyID = enter.m_ulSteamIDLobby;

                name       := SteamAPI_ISteamMatchmaking_GetLobbyData(steamMatchmaking, g_CurrentLobby.lobbyID, "name");
                players    := SteamAPI_ISteamMatchmaking_GetNumLobbyMembers(steamMatchmaking, g_CurrentLobby.lobbyID);
                maxPlayers := SteamAPI_ISteamMatchmaking_GetLobbyMemberLimit(steamMatchmaking, g_CurrentLobby.lobbyID);
                log_network("Joined lobby \"%\", players %/%.", to_string(name), players, maxPlayers);
        }
    }
}

member_state_change_to_string :: (stateChange: EChatMemberStateChange) -> string
{
    if stateChange ==
    {
        case .k_EChatMemberStateChangeEntered; return "entered";
        case .k_EChatMemberStateChangeLeft; return "left";
        case .k_EChatMemberStateChangeDisconnected; return "disconnected";
        case .k_EChatMemberStateChangeKicked; return "kicked";
        case .k_EChatMemberStateChangeBanned; return "banned";
    }

    return "unknown";
}

lobby_create :: (friendsOnly: bool, maxPlayers: s32)
{
    if g_CurrentLobby.lobbyID != 0
        lobby_leave();

    call := SteamAPI_ISteamMatchmaking_CreateLobby(steamMatchmaking, ifx friendsOnly then .ELobbyTypeFriendsOnly else .ELobbyTypePublic, maxPlayers);
    if call == 0
        log_network_error_box("Failed to create lobby: Steam API call failed.");
    else
        log_network("Creating lobby; %, max players: %", ifx friendsOnly then "friends Only" else "public", maxPlayers);
}

// Find the first tremble lobby.
lobby_join_first :: ()
{
    if (g_CurrentLobby.lobbyID != 0)
        lobby_leave();

    SteamAPI_ISteamMatchmaking_AddRequestLobbyListStringFilter(steamMatchmaking, "tremble", "yes!", .k_ELobbyComparisonEqual);
    SteamAPI_ISteamMatchmaking_AddRequestLobbyListFilterSlotsAvailable(steamMatchmaking, 1);
    SteamAPI_ISteamMatchmaking_RequestLobbyList(steamMatchmaking);
}

lobby_join :: (lobbyID: u64)
{
    if g_CurrentLobby.lobbyID != 0
        lobby_leave();

    call := SteamAPI_ISteamMatchmaking_JoinLobby(steamMatchmaking, lobbyID);
    if call == 0
        log_network_error_box("Failed to join lobby with ID %: Steam API call failed.", lobbyID);
    else
        log_network("Joining lobby with ID %.", lobbyID);
}

lobby_leave :: ()
{
    log_network("Leaving lobby with ID %.", g_CurrentLobby.lobbyID);
    SteamAPI_ISteamMatchmaking_LeaveLobby(steamMatchmaking, g_CurrentLobby.lobbyID);
    g_CurrentLobby = .{};
}

#scope_file

#import "Basic";
#import "JaiSteamworks";
