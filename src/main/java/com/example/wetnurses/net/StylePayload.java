package com.example.wetnurses.net;

import com.example.wetnurses.WetNurses;
import net.minecraft.network.PacketByteBuf;
import net.minecraft.network.codec.PacketCodec;
import net.minecraft.network.codec.PacketCodecs;
import net.minecraft.network.packet.CustomPayload;
import net.minecraft.util.Identifier;

public record StylePayload(int entityId, int hair, int skin, int outfit,
                           float breastScale, String name) implements CustomPayload {

    public static final CustomPayload.Id<StylePayload> ID =
            new CustomPayload.Id<>(Identifier.of(WetNurses.MOD_ID, "style"));

    public static final PacketCodec<PacketByteBuf, StylePayload> CODEC = PacketCodec.tuple(
            PacketCodecs.VAR_INT, StylePayload::entityId,
            PacketCodecs.VAR_INT, StylePayload::hair,
            PacketCodecs.VAR_INT, StylePayload::skin,
            PacketCodecs.VAR_INT, StylePayload::outfit,
            PacketCodecs.FLOAT, StylePayload::breastScale,
            PacketCodecs.STRING, StylePayload::name,
            StylePayload::new);

    @Override
    public Id<? extends CustomPayload> getId() { return ID; }
}