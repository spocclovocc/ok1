package com.example.wetnurses;

import com.example.wetnurses.net.OpenStyleScreenPayload;
import com.example.wetnurses.net.StylePayload;
import com.example.wetnurses.particle.ModParticles;
import com.example.wetnurses.sound.ModSounds;
import net.fabricmc.api.ModInitializer;
import net.fabricmc.fabric.api.networking.v1.PayloadTypeRegistry;
import net.fabricmc.fabric.api.networking.v1.ServerPlayNetworking;
import net.fabricmc.fabric.api.object.builder.v1.entity.FabricDefaultAttributeRegistry;
import net.minecraft.entity.EntityType;
import net.minecraft.entity.SpawnGroup;
import net.minecraft.item.Item;
import net.minecraft.item.SpawnEggItem;
import net.minecraft.registry.Registries;
import net.minecraft.registry.Registry;
import net.minecraft.server.network.ServerPlayerEntity;
import net.minecraft.util.Identifier;

public class WetNurses implements ModInitializer {
    public static final String MOD_ID = "wetnurses";

    public static final EntityType<WetNurseEntity> WET_NURSE =
            Registry.register(Registries.ENTITY_TYPE,
                    Identifier.of(MOD_ID, "wet_nurse"),
                    EntityType.Builder.create(WetNurseEntity::new, SpawnGroup.CREATURE)
                            .dimensions(0.6f, 1.95f).build());

    public static final Item WET_NURSE_SPAWN_EGG =
            Registry.register(Registries.ITEM,
                    Identifier.of(MOD_ID, "wet_nurse_spawn_egg"),
                    new SpawnEggItem(WET_NURSE, 0xF5D6C8, 0xE8A0A0, new Item.Settings()));

    public static final Item NURSE_STYLER =
            Registry.register(Registries.ITEM,
                    Identifier.of(MOD_ID, "nurse_styler"),
                    new Item(new Item.Settings().maxCount(1)));

    @Override
    public void onInitialize() {
        FabricDefaultAttributeRegistry.register(WET_NURSE, WetNurseEntity.createWetNurseAttributes());
        ModParticles.register();
        ModSounds.registerAll();

        PayloadTypeRegistry.playC2S().register(StylePayload.ID, StylePayload.CODEC);
        PayloadTypeRegistry.playS2C().register(OpenStyleScreenPayload.ID, OpenStyleScreenPayload.CODEC);

        ServerPlayNetworking.registerGlobalReceiver(StylePayload.ID, (payload, ctx) ->
                ctx.server().execute(() -> {
                    if (ctx.player().getWorld().getEntityById(payload.entityId()) instanceof WetNurseEntity nurse) {
                        nurse.applyStyle(payload.hair(), payload.skin(), payload.outfit(),
                                payload.breastScale(), payload.name());
                    }
                }));
    }
}