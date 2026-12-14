package com.example.wetnurses.client;

import com.example.wetnurses.WetNurseEntity;
import com.example.wetnurses.WetNurses;
import com.example.wetnurses.client.particle.LetdownParticle;
import com.example.wetnurses.net.OpenStyleScreenPayload;
import com.example.wetnurses.particle.ModParticles;
import net.fabricmc.api.ClientModInitializer;
import net.fabricmc.fabric.api.client.networking.v1.ClientPlayNetworking;
import net.fabricmc.fabric.api.client.particle.v1.ParticleFactoryRegistry;
import net.fabricmc.fabric.api.client.rendering.v1.EntityModelLayerRegistry;
import net.fabricmc.fabric.api.client.rendering.v1.EntityRendererRegistry;
import net.minecraft.client.render.entity.BipedEntityRenderer;
import net.minecraft.client.render.entity.EntityRendererFactory;
import net.minecraft.client.render.entity.model.EntityModelLayers;
import net.minecraft.client.util.math.MatrixStack;
import net.minecraft.client.render.VertexConsumerProvider;
import net.minecraft.util.Identifier;
import net.minecraft.util.math.RotationAxis;

public class WetNursesClient implements ClientModInitializer {

    @Override
    public void onInitializeClient() {
        EntityModelLayerRegistry.registerModelLayer(WetNurseModel.LAYER, WetNurseModel::getTexturedModelData);
        EntityRendererRegistry.register(WetNurses.WET_NURSE, NurseRenderer::new);

        ParticleFactoryRegistry.getInstance()
                .register(ModParticles.LETDOWN, LetdownParticle.Factory::new);

        ClientPlayNetworking.registerGlobalReceiver(OpenStyleScreenPayload.ID, (payload, ctx) ->
                ctx.client().execute(() ->
                        ctx.client().setScreen(new WetNurseConfigScreen(payload.entityId()))));
    }

    private static class NurseRenderer extends BipedEntityRenderer<WetNurseEntity, WetNurseModel> {

        NurseRenderer(EntityRendererFactory.Context ctx) {
            super(ctx, new WetNurseModel(ctx.getPart(WetNurseModel.LAYER)), 0.5f);
        }

        @Override
        public Identifier getTexture(WetNurseEntity entity) {
            return WetNurseSkinCache.get(entity.getSkinTone(), entity.getHairColor(), entity.getOutfitColor());
        }

        @Override
        public void render(WetNurseEntity entity, float yaw, float tickDelta,
                           MatrixStack matrices, VertexConsumerProvider vcp, int light) {
            if (entity.getNursePose() == WetNurseEntity.POSE_NURSE_LYING) {
                matrices.push();
                matrices.multiply(RotationAxis.POSITIVE_Z.rotationDegrees(90));
                matrices.translate(0, -1.3, -0.2);
                super.render(entity, yaw, tickDelta, matrices, vcp, light);
                matrices.pop();
            } else {
                super.render(entity, yaw, tickDelta, matrices, vcp, light);
            }
        }
    }
}