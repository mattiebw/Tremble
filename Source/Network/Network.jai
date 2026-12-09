Lobby_Member :: struct
{
    name: string;
    steamID: u64;
    identity: SteamNetworkingIdentity;
    playerEntity: Entity_ID;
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
g_ClockOffset:  float64;
g_ClockSynced:  bool;
g_BestRTT:      float64;
g_TimeSyncIn:   float32;

g_dataSentLastSecond:     u64     = 0;
g_dataReceivedLastSecond: u64     = 0;
g_dataSentThisSecond:     u64     = 0;
g_dataReceivedThisSecond: u64     = 0;
g_dataCounterTimer:       float32 = 0;

init_network :: () -> bool
{
    if !steam_init()
        return false;

    g_LocalMember = steam_id_to_lobby_member(g_LocalSteamID);

    log_network("Network initialized successfully.");
    return true;
}

network_update :: (dt: float64)
{
    if g_CurrentLobby.lobbyID != 0 && !g_CurrentLobby.isHost
    {
        g_TimeSyncIn -= xx dt;
        if g_TimeSyncIn <= 0.0
        {
            g_TimeSyncIn = 1.0;
            send_time_request();
        }
    }

    g_dataCounterTimer += xx dt;
    if g_dataCounterTimer >= 1.0
    {
        g_dataCounterTimer = 0.0;
        g_dataSentLastSecond     = g_dataSentThisSecond;
        g_dataReceivedLastSecond = g_dataReceivedThisSecond;
        g_dataSentThisSecond     = 0;
        g_dataReceivedThisSecond = 0;
        log_network("Data sent last second: % bytes, data received last second: % bytes", g_dataSentLastSecond, g_dataReceivedLastSecond);
    }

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

lobby_get_member_by_steamid :: (lobby: *Lobby, steamID: u64) -> member: *Lobby_Member
{
    for *lobby.members
    {
        if it.steamID == steamID
            return it;
    }

    return null;
}

reset_clock_sync :: ()
{
    g_ClockOffset = 0.0;
    g_ClockSynced = false;
    g_BestRTT     = 0.0;
}

Time_Request_Packet :: struct @Packet
{
    using #as base: Packet;

    requester:  u64;
    clientTime: float64;
}

handle_time_request_packet :: (packet: *Time_Request_Packet)
{
    reply := create_packet(Time_Reply_Packet);
    reply.clientSent = packet.clientTime;
    reply.hostTime   = LocalTimeNow();
    send_packet_to_steamid(*reply, packet.requester);
}

free_time_request_packet :: (packet: *Time_Request_Packet)
{
    // Nothing to free for this packet type.
}

send_time_request :: ()
{
    request := create_packet(Time_Request_Packet);
    request.requester  = g_LocalSteamID;
    request.clientTime = LocalTimeNow();
    send_packet_to_host(*request, reliable = false);
}

Time_Reply_Packet :: struct @Packet
{
    using #as base: Packet;

    clientSent: float64;
    hostTime:   float64;
}

handle_time_reply_packet :: (packet: *Time_Reply_Packet)
{
    now := LocalTimeNow();
    rtt := now - packet.clientSent;

    // High RTTs are likely anomalous, so we ignore them.
    if g_ClockSynced && rtt > g_BestRTT * 1.5
        return;

    if !g_ClockSynced || rtt < g_BestRTT
        g_BestRTT = rtt;

    g_ClockOffset = packet.hostTime + (rtt * 0.5) - now;
    g_ClockSynced = true;
}

free_time_reply_packet :: (packet: *Time_Reply_Packet)
{
    // Nothing to free for this packet type.
}

LocalTimeNow :: () -> time: float64 #expand
{
    return to_float64_seconds(current_time_monotonic());
}

NetworkTimeNow :: () -> time: float64
{
    return LocalTimeNow() + g_ClockOffset;
}

LOG_SECTION_NETWORK := Log_Section.{name = "Network"};

#scope_file

#import "Basic";
