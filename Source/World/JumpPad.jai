Apply_Jump_Pad_Packet :: struct @Packet
{
    using #as base: Packet;

    playerID: Entity_ID;
    force:    float32;
}

handle_apply_jump_pad_packet :: (packet: *Apply_Jump_Pad_Packet)
{
    player: *PlayerEntity = xx get_entity_from_container(*g_Game.world.entities, packet.playerID);
    if !player
    {
        log_network_error("Received apply jump pad packet for invalid player entity %.", packet.playerID);
        return;
    }

    player.velocity.y = packet.force;
}

free_apply_jump_pad_packet :: (packet: *Apply_Jump_Pad_Packet)
{
    // Nothing to free for this packet type.
}

JumpPadEntity :: struct @Entity
{
    using #as primEntity: PrimitiveEntity;

    model:     Asset_Ref(ModelAsset);          @Replicated @FGDModel @"?Path to the model asset for this entity."
    materials: [..]Asset_Ref(MaterialAsset);   @Replicated @"?Materials to use for the model, separated by semicolons."
    force:     float32 = 25;                   @Replicated @"?The force to apply to the player when they touch the jump pad."

    update = (e: *Entity, dt: float64)
    {
        if g_CurrentLobby.lobbyID != 0 && g_CurrentLobby.isHost return;

        jumpPad := cast(*JumpPadEntity) e;
        padPos  := jumpPad.transform.position;

        for *player : e.world.entities.playerentity_bucket // mware(@hack): we need some way to get the bucket from the type
        {
            diff := player.transform.position - padPos;
            if abs(diff.x) < 2.0 && abs(diff.y) < 1.5 && abs(diff.z) < 2.0
            {
                if player.member.steamID == g_LocalSteamID
                {
                    player.velocity.y = jumpPad.force;
                }
                else
                {
                    packet := create_packet(Apply_Jump_Pad_Packet);
                    packet.playerID = player.id;
                    packet.force    = jumpPad.force;
                    send_packet_to_steamid(*packet, player.member.steamID);
                }
            }
        }
    };

    render = (e: *Entity, renderer: *Renderer)
    {
        jumpPad := cast(*JumpPadEntity) e;

        if (jumpPad.model.asset)
            draw_model(renderer, jumpPad.model.asset, *jumpPad.transform, jumpPad.materials);
    };
}

#scope_file
