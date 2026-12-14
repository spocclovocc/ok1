package com.example.wetnurses.client;

import com.example.wetnurses.WetNurseEntity;
import com.example.wetnurses.WetNurses;
import net.minecraft.client.model.BipedEntityModel;
import net.minecraft.client.model.Dilation;
import net.minecraft.client.model.ModelData;
import net.minecraft.client.model.ModelPart;
import net.minecraft.client.model.ModelPartBuilder;
import net.minecraft.client.model.ModelTransform;
import net.minecraft.client.model.TexturedModelData;
import net.minecraft.client.render.entity.model.EntityModelLayer;
import net.minecraft.util.Identifier;
import net.minecraft.util.math.MathHelper;

import java.util.HashMap;
import java.util.Map;

public class WetNurseModel extends BipedEntityModel<WetNurseEntity> {

    public static final EntityModelLayer LAYER =
            new EntityModelLayer(Identifier.of(WetNurses.MOD_ID, "wet_nurse"), "main");

    private final ModelPart breasts;

    private static class Jiggle {
        float y, vy, x, vx, squash;
    }
    private static final Map<Integer, Jiggle> JIGGLES = new HashMap<>();
    private long lastNano = 0;

    public WetNurseModel(ModelPart root) {
        super(root);
        this.breasts = root.getChild("body").getChild("breasts");
    }

    public static TexturedModelData getTexturedModelData() {
        ModelData data = BipedEntityModel.getModelData(Dilation.NONE, 0.0f);
        data.getRoot().addChild("breasts",
                ModelPartBuilder.create()
                        .uv(20, 20)
                        .cuboid(-3.6f, 3.0f, -5.2f, 3.2f, 3.2f, 3.2f)
                        .cuboid(0.4f, 3.0f, -5.2f, 3.2f, 3.2f, 3.2f),
                ModelTransform.NONE);
        return TexturedModelData.of(data, 64, 64);
    }

    @Override
    public void setAngles(WetNurseEntity entity, float limbAngle, float limbDistance,
                          float tickDelta, float animationProgress, float headYaw, float headPitch) {
        super.setAngles(entity, limbAngle, limbDistance, tickDelta, animationProgress, headYaw, headPitch);

        byte pose = entity.getNursePose();
        float arousal = entity.getArousal();
        float breastScale = entity.getBreastScale();
        float fullness = entity.getMilkLevel() / 100.0f;

        boolean walking = limbDistance > 0.1f;
        boolean sprinting = limbDistance > 0.75f;

        if (walking && pose == WetNurseEntity.POSE_IDLE) {
            float amp = sprinting ? 2.0f : 1.6f;
            leftLeg.pitch = MathHelper.cos(limbAngle) * 1.4f * limbDistance * (amp / 1.6f);
            rightLeg.pitch = MathHelper.cos(limbAngle + (float) Math.PI) * 1.4f * limbDistance * (amp / 1.6f);

            float sway = MathHelper.sin(limbAngle * 0.5f) * (sprinting ? 0.18f : 0.1f);
            body.roll = sway;
            leftArm.roll += sway * 0.5f;
            rightArm.roll -= sway * 0.5f;

            float armAmp = sprinting ? 1.7f : 1.3f;
            leftArm.pitch = MathHelper.cos(limbAngle) * 1.4f * limbDistance * armAmp * 0.25f;
            rightArm.pitch = MathHelper.cos(limbAngle + (float) Math.PI) * 1.4f * limbDistance * armAmp * 0.25f;

            if (sprinting) {
                body.pitch = 0.25f;
                head.pitch -= 0.15f;
            }
        }

        Jiggle j = JIGGLES.computeIfAbsent(entity.getId(), id -> new Jiggle());
        long now = System.nanoTime();
        float dt = lastNano == 0 ? 0.05f : Math.min((now - lastNano) / 1_000_000_000f, 0.1f);
        lastNano = now;

        float milkScale = 0.55f + fullness * 0.85f;
        float scale = breastScale * milkScale;

        float driveY = 0.0f, driveX = 0.0f;

        if (walking) {
            float freq = sprinting ? 2.0f : 1.0f;
            driveY -= Math.abs(MathHelper.cos(limbAngle * freq)) * (sprinting ? 0.9f : 0.45f) * limbDistance * scale;
            driveX += MathHelper.sin(limbAngle * freq) * 0.25f * limbDistance * scale;
        }
        driveY -= MathHelper.sin(animationProgress * (arousal > 0.5f ? 0.14f : 0.08f)) * 0.35f * (0.5f + arousal);
        if (arousal > 0.4f) {
            driveX += MathHelper.sin(animationProgress * 2.2f) * 0.3f * (arousal - 0.4f) * 2.0f;
            driveY -= Math.abs(MathHelper.sin(animationProgress * 2.6f)) * 0.25f * (arousal - 0.4f) * 2.0f;
        }
        driveY -= (float) entity.getVelocity().y * 0.8f * scale;

        float stiffness = 60.0f + arousal * 40.0f;
        float damping = 7.0f;
        j.vy += (-stiffness * j.y - damping * j.vy + driveY * stiffness * 0.5f) * dt;
        j.y += j.vy * dt;
        j.vx += (-stiffness * j.x - damping * j.vx + driveX * stiffness * 0.5f) * dt;
        j.x += j.vx * dt;
        j.y = MathHelper.clamp(j.y, -4.0f, 4.0f);
        j.x = MathHelper.clamp(j.x, -4.0f, 4.0f);
        j.squash = MathHelper.clamp(j.vy * 0.006f, -0.12f, 0.12f);

        breasts.xScale = scale * (1.0f - j.squash);
        breasts.yScale = scale * (1.0f + j.squash * 0.6f);
        breasts.zScale = scale * (1.0f - j.squash * 0.5f);
        breasts.pivotY = 3.0f + j.y;
        breasts.pivotX = j.x * 0.4f;
        breasts.pivotZ = j.y * 0.3f;
        breasts.pitch = fullness * 0.08f + arousal * 0.04f;

        switch (pose) {
            case 1 -> {
                head.pitch = 0.55f;
                leftArm.pitch = -1.0f; rightArm.pitch = -1.0f;
                leftArm.yaw = 0.5f;   rightArm.yaw = -0.5f;
                body.pitch = -0.08f;
            }
            case 2 -> {
                head.pitch = -0.3f;
                head.roll = 0.2f;
                leftArm.pitch = -2.6f; leftArm.yaw = 0.7f;
                rightArm.pitch = -1.4f; rightArm.yaw = -0.4f;
            }
            case 3 -> {
                head.pitch = -0.45f;
                head.roll = -0.25f;
                rightArm.pitch = -1.75f; rightArm.yaw = 0.6f;
                rightArm.roll = 0.5f;
                leftArm.pitch = -0.5f;  leftArm.roll = -0.4f;
                float work = MathHelper.sin(animationProgress * 0.6f) * 0.15f;
                rightArm.pitch += work;
            }
            default -> {
                float breathe = MathHelper.sin(animationProgress * 0.09f) * 0.02f;
                body.pitch = breathe;
                body.roll = 0.05f;
            }
        }
    }
}