package com.example.wetnurses.sound;

import com.example.wetnurses.WetNurses;
import net.minecraft.registry.Registries;
import net.minecraft.registry.Registry;
import net.minecraft.sound.SoundEvent;
import net.minecraft.util.Identifier;

public class ModSounds {
    public static final SoundEvent NURSING_SUCK = register("nursing_suck");
    public static final SoundEvent LETDOWN_SPRAY = register("letdown_spray");
    public static final SoundEvent SATISFIED_SIGH = register("satisfied_sigh");
    public static final SoundEvent SELF_MILK = register("self_milk");

    private static SoundEvent register(String name) {
        Identifier id = Identifier.of(WetNurses.MOD_ID, name);
        return Registry.register(Registries.SOUND_EVENT, id, SoundEvent.of(id));
    }

    public static void registerAll() {}
}