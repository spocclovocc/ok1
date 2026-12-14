package com.example.wetnurses.particle;

import com.example.wetnurses.WetNurses;
import net.minecraft.registry.Registries;
import net.minecraft.registry.Registry;
import net.minecraft.util.Identifier;

public class ModParticles {
    public static final LetdownParticleType LETDOWN = new LetdownParticleType();

    public static void register() {
        Registry.register(Registries.PARTICLE_TYPE,
                Identifier.of(WetNurses.MOD_ID, "letdown"), LETDOWN);
    }
}