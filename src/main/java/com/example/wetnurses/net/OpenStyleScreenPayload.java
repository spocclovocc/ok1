package com.example.wetnurses.net;

import com.example.wetnurses.WetNurses;
import net.minecraft.network.PacketByteBuf;
import net.minecraft.network.codec.PacketCodec;
import net.minecraft.network.codec.PacketCodecs;
import net.minecraft.network.packet.CustomPayload;
import net.minecraft.util.Identifier;

public record OpenStyleScreenPayload(int entityId) implements CustomPayload {

    public static final CustomPayload.Id<OpenStyleScreenPayload> ID =
            new CustomPayload.Id<>(Identifier.of(WetNurses.MOD_ID, "open_style"));

    public static final PacketCodec<PacketByteBuf, OpenStyleScreenPayload> CODEC =
            PacketCodecs.VAR_INT.xmap(OpenStyleScreenPayload::new, OpenStyleScreenPayload::entityId);

    @Override
    public Id<? extends CustomPayload> getId() { return ID; }
}