package com.example.wetnurses.client.particle;

import net.minecraft.client.particle.Particle;
import net.minecraft.client.particle.ParticleFactory;
import net.minecraft.client.particle.SpriteBillboardParticle;
import net.minecraft.client.particle.SpriteProvider;
import net.minecraft.client.world.ClientWorld;
import net.minecraft.particle.SimpleParticleType;

public class LetdownParticle extends SpriteBillboardParticle {

    protected LetdownParticle(ClientWorld world, double x, double y, double z,
                              double vx, double vy, double vz) {
        super(world, x, y, z, vx, vy, vz);
        this.gravityStrength = 0.9f;
        this.maxAge = 20 + random.nextInt(15);
        this.scale = 0.08f + random.nextFloat() * 0.05f;
        this.collidesWithWorld = true;
        this.velocityX = vx;
        this.velocityY = vy + 0.05;
        this.velocityZ = vz;
    }

    @Override
    public void tick() {
        super.tick();
        this.velocityX *= 0.92;
        this.velocityZ *= 0.92;
    }

    public record Factory(SpriteProvider sprites) implements ParticleFactory<SimpleParticleType> {
        @Override
        public Particle create(SimpleParticleType type, ClientWorld world,
                              double x, double y, double z, double vx, double vy, double vz) {
            LetdownParticle particle = new LetdownParticle(world, x, y, z, vx, vy, vz);
            sprites.setSprite(particle);
            return particle;
        }
    }
}