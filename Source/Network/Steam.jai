steamMatchmaking: *ISteamMatchmaking;
steamUtils:       *ISteamUtils;
steamUser:        *ISteamUser;
steamMessages:    *ISteamNetworkingMessages;
steamNetUtils:    *ISteamNetworkingUtils;
steamFriends:     *ISteamFriends;

g_NetworkInitialised: bool = false;
g_LocalSteamID:       u64 = 0;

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
    steamMessages    = SteamAPI_SteamNetworkingMessages_SteamAPI_v002();
    steamNetUtils    = SteamAPI_SteamNetworkingUtils_SteamAPI_v004();
    steamFriends     = SteamAPI_SteamFriends_v017();

    // We will be using the Steam relay network for p2p networking.
    // Therefore, we should init this now. We could wait until we actually use it,
    // but then there would be a small delay.
    SteamAPI_ISteamNetworkingUtils_InitRelayNetworkAccess(steamNetUtils);

    g_LocalSteamID = SteamAPI_ISteamUser_GetSteamID(steamUser);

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
                
                name := tprint("%'s TREMBLE lobby\0", steam_get_persona_name());
                success := SteamAPI_ISteamMatchmaking_SetLobbyData(steamMatchmaking, create.m_ulSteamIDLobby, "name", name.data);
                if !success
                    log_network_error_box("Failed to set lobby name: Steam API call failed.");
                success = SteamAPI_ISteamMatchmaking_SetLobbyData(steamMatchmaking, create.m_ulSteamIDLobby, "tremble", "yes!");
                if !success
                    log_network_error_box("Failed to set lobby data: Steam API call failed.");

                log_network("Successfully created lobby with ID %.", create.m_ulSteamIDLobby);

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
                update := cast(*LobbyChatUpdate_t) msg.m_pubParam;
                handle_lobby_chat_update(update);

            case LobbyEnter_t.k_iCallback;
                enter := cast(*LobbyEnter_t) msg.m_pubParam;
                handle_lobby_enter(enter);
                
            case SteamRelayNetworkStatus_t.k_iCallback;
                status := cast(*SteamRelayNetworkStatus_t) msg.m_pubParam;
                log_network("Steam relay network status: %", status.m_eAvail);
                if status.m_eAvail == .Current
                    g_NetworkInitialised = true;

            case SteamNetworkingMessagesSessionRequest_t.k_iCallback;
                request := cast(*SteamNetworkingMessagesSessionRequest_t) msg.m_pubParam;
                handle_session_request(request);

            case SteamNetworkingMessagesSessionFailed_t.k_iCallback;
                failed := cast(*SteamNetworkingMessagesSessionFailed_t) msg.m_pubParam;
                log_network_error_box("Steam networking session failed; % (%).", failed.m_info.m_eEndReason, to_string(failed.m_info.m_szEndDebug.data));
        }
    }

    messages: [32]*SteamNetworkingMessage_t;
    while true
    {
        numMessages := SteamAPI_ISteamNetworkingMessages_ReceiveMessagesOnChannel(steamMessages, TREMBLE_CHANNEL, messages.data, xx messages.count);
        if numMessages <= 0
            break;

        for 0..numMessages-1
        {
            message := messages[it];
            g_dataReceivedThisSecond += xx message.m_cbSize;
            handle_message(message);
            SteamAPI_SteamNetworkingMessage_t_Release(message);
        }
    }
}

handle_lobby_chat_update :: (update: *LobbyChatUpdate_t)
{
    if update.m_ulSteamIDLobby != g_CurrentLobby.lobbyID
        return;

    log_network("Player %: %", member_state_change_to_string(xx update.m_rgfChatMemberStateChange), update.m_ulSteamIDUserChanged);
    if update.m_rgfChatMemberStateChange ==
    {
        case xx EChatMemberStateChange.EChatMemberStateChangeEntered;
            member := Lobby_Member.{
                name = to_string(SteamAPI_ISteamFriends_GetFriendPersonaName(steamFriends, update.m_ulSteamIDUserChanged)),
                steamID = update.m_ulSteamIDUserChanged
            };
            SteamAPI_SteamNetworkingIdentity_SetSteamID64(*member.identity, member.steamID);
            array_add(*g_CurrentLobby.members, member);
            if g_CurrentLobby.isHost
            {
                replicate_current_world_state_to_member(*member);
                
                // Send them a handshake packet so that they know initial data has been sent.
                packet := create_packet(Handshake_Packet);
                packet.sourceId = g_LocalSteamID;
                send_packet_to_steamid(*packet, member.steamID);
            }
        case xx EChatMemberStateChange.EChatMemberStateChangeLeft;
            for g_CurrentLobby.members
            {
                if it.steamID == update.m_ulSteamIDUserChanged
                {
                    remove it;
                    break;
                }
            }

            // @mware(@todo @hack)
            for g_Game.world.entities.playerentity_bucket
            {
                if it.owner == update.m_ulSteamIDUserChanged
                {
                    destroy_entity(*g_Game.world.entities, it.id);
                    break;
                }
            }
    }
}

handle_lobby_enter :: (enter: *LobbyEnter_t)
{
    if enter.m_EChatRoomEnterResponse != xx EChatRoomEnterResponse.EChatRoomEnterResponseSuccess
    {
        log_network_error_box("Failed to join lobby with ID %: %", enter.m_ulSteamIDLobby, enter.m_EChatRoomEnterResponse);
        return;
    }

    lobby_reset(*g_CurrentLobby);

    owner := SteamAPI_ISteamMatchmaking_GetLobbyOwner(steamMatchmaking, enter.m_ulSteamIDLobby);
    g_CurrentLobby.host    = steam_id_to_lobby_member(owner);
    g_CurrentLobby.isHost  = g_CurrentLobby.host.steamID == g_LocalSteamID;
    g_CurrentLobby.lobbyID = enter.m_ulSteamIDLobby;

    name       := SteamAPI_ISteamMatchmaking_GetLobbyData(steamMatchmaking, g_CurrentLobby.lobbyID, "name");
    players    := SteamAPI_ISteamMatchmaking_GetNumLobbyMembers(steamMatchmaking, g_CurrentLobby.lobbyID);
    maxPlayers := SteamAPI_ISteamMatchmaking_GetLobbyMemberLimit(steamMatchmaking, g_CurrentLobby.lobbyID);
    log_network("Joined lobby \"%\", players %/%.", to_string(name), players, maxPlayers);

    for 0..players-1
    {
        memberID := SteamAPI_ISteamMatchmaking_GetLobbyMemberByIndex(steamMatchmaking, g_CurrentLobby.lobbyID, it);
        if memberID == 0
            continue;

        member := steam_id_to_lobby_member(memberID);
        array_add(*g_CurrentLobby.members, member);
    }
}

handle_session_request :: (request: *SteamNetworkingMessagesSessionRequest_t)
{
    sender  := SteamAPI_SteamNetworkingIdentity_GetSteamID64(*request.m_identityRemote);
    if g_CurrentLobby.isHost
    {
        isMember := false;
        for g_CurrentLobby.members
        {
            if it.steamID == sender
            {
                isMember = true;
                break;
            }
        }
        if !isMember
        {
            log_network_error_box("Received session request from non-lobby member %.", sender);
            return;
        }
        SteamAPI_ISteamNetworkingMessages_AcceptSessionWithUser(steamMessages, *request.m_identityRemote);
    }
    else
    {
        if sender == g_LocalSteamID
        {
            log_network_error_box("Received session request from self?");
            return;
        }
        if sender != g_CurrentLobby.host.steamID
        {
            log_network_error_box("Received session request from non-host %.", sender);
            return;
        }
        SteamAPI_ISteamNetworkingMessages_AcceptSessionWithUser(steamMessages, *request.m_identityRemote);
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

CheckNetworkInitialised :: (what: string) #expand
{
    if !g_NetworkInitialised
    {
        log_network_error_box("Failed to %: network not initialized.", what);
        `return;
    }
}

lobby_create :: (friendsOnly: bool, maxPlayers: s32)
{
    CheckNetworkInitialised("create lobby");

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
    CheckNetworkInitialised("join first lobby");

    if (g_CurrentLobby.lobbyID != 0)
        lobby_leave();

    SteamAPI_ISteamMatchmaking_AddRequestLobbyListStringFilter(steamMatchmaking, "tremble", "yes!", .k_ELobbyComparisonEqual);
    SteamAPI_ISteamMatchmaking_AddRequestLobbyListFilterSlotsAvailable(steamMatchmaking, 1);
    SteamAPI_ISteamMatchmaking_RequestLobbyList(steamMatchmaking);
}

lobby_join :: (lobbyID: u64)
{
    CheckNetworkInitialised("join lobby");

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
    CheckNetworkInitialised("leave lobby");

    if g_CurrentLobby.lobbyID == 0
    {
        log_network_error_box("Failed to leave lobby: not currently in a lobby.");
        return;
    }

    if g_CurrentLobby.isHost
    {
        log_network("Leaving lobby with ID % as host; all members will be disconnected.", g_CurrentLobby.lobbyID);
        disbandPacket := create_packet(Lobby_Disband_Packet);
        send_packet_to_lobby(*disbandPacket);
    }
    else
        log_network("Leaving lobby with ID %.", g_CurrentLobby.lobbyID);
    
    SteamAPI_ISteamMatchmaking_LeaveLobby(steamMatchmaking, g_CurrentLobby.lobbyID);
    lobby_reset(*g_CurrentLobby);

    world_change_map(*g_Game.world, g_Game.world.currentMap);
}

steam_id_to_lobby_member :: (steamID: u64) -> Lobby_Member
{
    member: Lobby_Member;
    member.steamID = steamID;
    member.name = to_string(SteamAPI_ISteamFriends_GetFriendPersonaName(steamFriends, steamID));
    SteamAPI_SteamNetworkingIdentity_SetSteamID64(*member.identity, steamID);
    return member;
}

#scope_file

#import "Basic";
#import "JaiSteamworks";
