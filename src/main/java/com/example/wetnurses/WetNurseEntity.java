package com.example.wetnurses;

import com.example.wetnurses.net.OpenStyleScreenPayload;
import com.example.wetnurses.particle.ModParticles;
import com.example.wetnurses.sound.ModSounds;
import net.fabricmc.fabric.api.networking.v1.ServerPlayNetworking;
import net.minecraft.entity.EntityPose;
import net.minecraft.entity.EntityType;
import net.minecraft.entity.ai.goal.LookAtEntityGoal;
import net.minecraft.entity.ai.goal.LookAroundGoal;
import net.minecraft.entity.ai.goal.WanderAroundFarGoal;
import net.minecraft.entity.attribute.DefaultAttributeContainer;
import net.minecraft.entity.attribute.EntityAttributes;
import net.minecraft.entity.data.DataTracker;
import net.minecraft.entity.data.TrackedData;
import net.minecraft.entity.data.TrackedDataHandlerRegistry;
import net.minecraft.entity.damage.DamageSource;
import net.minecraft.entity.effect.StatusEffectInstance;
import net.minecraft.entity.effect.StatusEffects;
import net.minecraft.entity.mob.PathAwareEntity;
import net.minecraft.entity.player.PlayerEntity;
import net.minecraft.nbt.NbtCompound;
import net.minecraft.particle.ParticleTypes;
import net.minecraft.server.network.ServerPlayerEntity;
import net.minecraft.sound.SoundEvents;
import net.minecraft.text.Text;
import net.minecraft.util.ActionResult;
import net.minecraft.util.Formatting;
import net.minecraft.util.Hand;
import net.minecraft.util.math.MathHelper;
import net.minecraft.util.math.Vec3d;
import net.minecraft.world.World;

import java.util.UUID;

public class WetNurseEntity extends PathAwareEntity {

    public static final byte POSE_IDLE = 0;
    public static final byte POSE_NURSE_STANDING = 1;
    public static final byte POSE_NURSE_LYING = 2;
    public static final byte POSE_SELF_MILK = 3;

    private static final TrackedData<Integer> MILK =
            DataTracker.registerData(WetNurseEntity.class, TrackedDataHandlerRegistry.INTEGER);
    private static final TrackedData<Integer> HAIR_COLOR =
            DataTracker.registerData(WetNurseEntity.class, TrackedDataHandlerRegistry.INTEGER);
    private static final TrackedData<Integer> SKIN_TONE =
            DataTracker.registerData(WetNurseEntity.class, TrackedDataHandlerRegistry.INTEGER);
    private static final TrackedData<Integer> OUTFIT_COLOR =
            DataTracker.registerData(WetNurseEntity.class, TrackedDataHandlerRegistry.INTEGER);
    private static final TrackedData<Float> BREAST_SCALE =
            DataTracker.registerData(WetNurseEntity.class, TrackedDataHandlerRegistry.FLOAT);
    private static final TrackedData<Byte> NURSE_POSE =
            DataTracker.registerData(WetNurseEntity.class, TrackedDataHandlerRegistry.BYTE);
    private static final TrackedData<Float> AROUSAL =
            DataTracker.registerData(WetNurseEntity.class, TrackedDataHandlerRegistry.FLOAT);

    public static final int MAX_MILK = 100;
    public static final int MILK_PER_MEAL = 20;
    private static final int MILK_REGEN_INTERVAL = 40;
    private static final int SESSION_TICKS = 100;
    private static final int SESSION_COOLDOWN = 60;
    private static final float AROUSAL_GAIN_PER_SESSION = 0.35f;
    private static final float AROUSAL_DECAY = 0.0012f;

    private UUID nursingPlayer;
    private int nursingTicksLeft;
    private int sessionCooldown;
    private int milkRegenCounter;
    private int selfMilkTicks;
    private int selfMilkCooldown = 100;

    public WetNurseEntity(EntityType<? extends WetNurseEntity> type, World world) {
        super(type, world);
    }

    public static DefaultAttributeContainer.Builder createWetNurseAttributes() {
        return PathAwareEntity.createMobAttributes()
                .add(EntityAttributes.GENERIC_MAX_HEALTH, 30.0)
                .add(EntityAttributes.GENERIC_MOVEMENT_SPEED, 0.28)
                .add(EntityAttributes.GENERIC_FOLLOW_RANGE, 32.0);
    }

    @Override
    protected void initDataTracker(DataTracker.Builder builder) {
        super.initDataTracker(builder);
        builder.add(MILK, MAX_MILK);
        builder.add(HAIR_COLOR, 0xD9A5B3);
        builder.add(SKIN_TONE, 0xEFC3A4);
        builder.add(OUTFIT_COLOR, 0xF6F1EE);
        builder.add(BREAST_SCALE, 1.0f);
        builder.add(NURSE_POSE, POSE_IDLE);
        builder.add(AROUSAL, 0.0f);
    }

    @Override
    public void writeCustomDataToNbt(NbtCompound nbt) {
        super.writeCustomDataToNbt(nbt);
        nbt.putInt("Milk", getMilkLevel());
        nbt.putInt("HairColor", getHairColor());
        nbt.putInt("SkinTone", getSkinTone());
        nbt.putInt("OutfitColor", getOutfitColor());
        nbt.putFloat("BreastScale", getBreastScale());
        nbt.putFloat("Arousal", getArousal());
    }

    @Override
    public void readCustomDataFromNbt(NbtCompound nbt) {
        super.readCustomDataFromNbt(nbt);
        setMilkLevel(nbt.getInt("Milk"));
        if (nbt.contains("HairColor")) dataTracker.set(HAIR_COLOR, nbt.getInt("HairColor"));
        if (nbt.contains("SkinTone")) dataTracker.set(SKIN_TONE, nbt.getInt("SkinTone"));
        if (nbt.contains("OutfitColor")) dataTracker.set(OUTFIT_COLOR, nbt.getInt("OutfitColor"));
        if (nbt.contains("BreastScale")) dataTracker.set(BREAST_SCALE, nbt.getFloat("BreastScale"));
        if (nbt.contains("Arousal")) setArousal(nbt.getFloat("Arousal"));
    }

    public int getMilkLevel() { return dataTracker.get(MILK); }
    public void setMilkLevel(int v) { dataTracker.set(MILK, MathHelper.clamp(v, 0, MAX_MILK)); }
    public int getHairColor() { return dataTracker.get(HAIR_COLOR); }
    public int getSkinTone() { return dataTracker.get(SKIN_TONE); }
    public int getOutfitColor() { return dataTracker.get(OUTFIT_COLOR); }
    public float getBreastScale() { return dataTracker.get(BREAST_SCALE); }
    public byte getNursePose() { return dataTracker.get(NURSE_POSE); }
    public float getArousal() { return dataTracker.get(AROUSAL); }
    public void setArousal(float v) { dataTracker.set(AROUSAL, MathHelper.clamp(v, 0f, 1f)); }

    public void applyStyle(int hair, int skin, int outfit, float breastScale, String name) {
        dataTracker.set(HAIR_COLOR, hair);
        dataTracker.set(SKIN_TONE, skin);
        dataTracker.set(OUTFIT_COLOR, outfit);
        dataTracker.set(BREAST_SCALE, MathHelper.clamp(breastScale, 0.2f, 3.0f));
        if (!name.isBlank()) setCustomName(Text.literal(name.trim()));
    }

    @Override
    protected void initGoals() {
        goalSelector.add(3, new WanderAroundFarGoal(this, 0.6));
        goalSelector.add(6, new LookAtEntityGoal(this, PlayerEntity.class, 8.0f));
        goalSelector.add(6, new LookAroundGoal(this));
    }

    @Override
    public void tick() {
        super.tick();
        if (world.isClient) return;

        if (++milkRegenCounter >= MILK_REGEN_INTERVAL) {
            milkRegenCounter = 0;
            if (getMilkLevel() < MAX_MILK) setMilkLevel(getMilkLevel() + 1);
        }
        if (sessionCooldown > 0) sessionCooldown--;
        if (selfMilkCooldown > 0) selfMilkCooldown--;

        if (getNursePose() == POSE_IDLE) setArousal(getArousal() - AROUSAL_DECAY);

        if (getArousal() > 0.65f && age % 30 == 0 && world.random.nextFloat() < 0.4f) {
            world.spawnParticles(ParticleTypes.HEART,
                    getX() + (random.nextDouble() - 0.5) * 0.4,
                    getY() + 2.0, getZ(), 1, 0.05, 0.05, 0.05, 0.0);
        }

        if (nursingPlayer != null) {
            tickNursing();
        } else if (getNursePose() == POSE_SELF_MILK) {
            tickSelfMilk();
        } else {
            maybeSelfMilk();
        }
    }

    @Override
    public ActionResult interactMob(PlayerEntity player, Hand hand) {
        if (player.getStackInHand(hand).isOf(WetNurses.NURSE_STYLER)) {
            if (!world.isClient && player instanceof ServerPlayerEntity sp) {
                ServerPlayNetworking.send(sp, new OpenStyleScreenPayload(this.getId()));
            }
            return ActionResult.SUCCESS;
        }
        if (!player.getStackInHand(hand).isEmpty()) return super.interactMob(player, hand);
        if (world.isClient) return ActionResult.SUCCESS;

        if (getNursePose() != POSE_IDLE || nursingPlayer != null) {
            player.sendMessage(Text.literal("She is busy right now...")
                    .formatted(Formatting.GRAY), true);
            return ActionResult.SUCCESS;
        }
        if (sessionCooldown > 0) {
            player.sendMessage(Text.literal("She is catching her breath... ("
                    + (sessionCooldown / 20 + 1) + "s)").formatted(Formatting.GRAY), true);
            return ActionResult.SUCCESS;
        }
        if (getMilkLevel() < MILK_PER_MEAL) {
            player.sendMessage(Text.literal("Her breasts feel soft and empty. Milk: ")
                    .formatted(Formatting.GRAY)
                    .append(Text.literal(bar(getMilkLevel(), MAX_MILK)).formatted(Formatting.LIGHT_PURPLE)), true);
            return ActionResult.SUCCESS;
        }

        boolean lying = player.isSneaking();
        nursingPlayer = player.getUuid();
        nursingTicksLeft = SESSION_TICKS;
        getNavigation().stop();

        if (lying) {
            dataTracker.set(NURSE_POSE, POSE_NURSE_LYING);
            player.sendMessage(Text.literal("She lies back and pulls you gently on top of her...")
                    .formatted(Formatting.LIGHT_PURPLE), false);
        } else {
            dataTracker.set(NURSE_POSE, POSE_NURSE_STANDING);
            player.sendMessage(Text.literal("She cradles your head to her chest...")
                    .formatted(Formatting.LIGHT_PURPLE), false);
        }

        letdownBurst(24);
        playSound(ModSounds.LETDOWN_SPRAY, 0.9f, 1.0f);
        playSound(ModSounds.NURSING_SUCK, 0.8f, 1.0f);
        return ActionResult.SUCCESS;
    }

    private void tickNursing() {
        PlayerEntity player = world.getPlayerByUuid(nursingPlayer);
        if (player == null || !player.isAlive()) { endNursing(); return; }
        nursingTicksLeft--;

        boolean lying = getNursePose() == POSE_NURSE_LYING;

        if (lying) {
            player.setPose(EntityPose.SLEEPING);
            player.setPosition(getX(), getY() + 0.35, getZ());
            player.setYaw(bodyYaw);
            player.setBodyYaw(bodyYaw);
            player.setHeadYaw(bodyYaw);
        } else {
            Vec3d fwd = Vec3d.fromPolar(0.0f, bodyYaw);
            Vec3d t = getPos().add(fwd.multiply(0.62));
            player.setPosition(t.x, getY(), t.z);
            player.setSneaking(true);
            double dx = getX() - player.getX(), dz = getZ() - player.getZ();
            float yaw = (float) (MathHelper.atan2(dz, dx) * 57.2957763671875) - 90.0f;
            player.setYaw(yaw); player.setBodyYaw(yaw); player.setHeadYaw(yaw);
        }
        player.setVelocity(Vec3d.ZERO);
        player.fallDistance = 0.0f;
        getNavigation().stop();
        getLookControl().lookAt(player.getX(), player.getEyeY(), player.getZ());

        setArousal(getArousal() + 0.004f);

        if (age % 20 == 0) {
            playSound(ModSounds.NURSING_SUCK, 0.7f, 0.85f + random.nextFloat() * 0.15f);
            player.getHungerManager().add(1, 0.4f);
            letdownBurst(3);
            player.sendMessage(Text.literal("Nursing... ")
                    .formatted(Formatting.LIGHT_PURPLE)
                    .append(Text.literal(bar(SESSION_TICKS - nursingTicksLeft, SESSION_TICKS))
                            .formatted(Formatting.LIGHT_PURPLE)), true);
        }

        if (nursingTicksLeft <= 0) finishNursing(player);
    }

    private void finishNursing(PlayerEntity player) {
        player.setSneaking(false);
        if (getNursePose() == POSE_NURSE_LYING) player.setPose(EntityPose.STANDING);

        player.addStatusEffect(new StatusEffectInstance(StatusEffects.REGENERATION, 20 * 15, 0));
        player.addStatusEffect(new StatusEffectInstance(StatusEffects.ABSORPTION, 20 * 60, 1));
        player.getHungerManager().add(8, 1.0f);

        player.sendMessage(Text.literal(
                        "She cradles you with a warm, flustered smile. You feel full, drowsy and content. ")
                .formatted(Formatting.LIGHT_PURPLE)
                .append(Text.literal("\u2665").formatted(Formatting.RED)), false);

        setMilkLevel(getMilkLevel() - MILK_PER_MEAL);
        setArousal(Math.min(1f, getArousal() + AROUSAL_GAIN_PER_SESSION));
        sessionCooldown = SESSION_COOLDOWN;
        playSound(ModSounds.SATISFIED_SIGH, 1.0f, 1.3f);
        playSound(SoundEvents.ENTITY_PLAYER_LEVELUP, 0.4f, 1.3f);
        endNursing();
    }

    private void endNursing() {
        if (nursingPlayer != null) {
            PlayerEntity p = world.getPlayerByUuid(nursingPlayer);
            if (p != null) { p.setSneaking(false); p.setPose(EntityPose.STANDING); }
        }
        nursingPlayer = null;
        nursingTicksLeft = 0;
        if (getNursePose() == POSE_NURSE_STANDING || getNursePose() == POSE_NURSE_LYING) {
            dataTracker.set(NURSE_POSE, POSE_IDLE);
        }
    }

    private void maybeSelfMilk() {
        if (selfMilkCooldown > 0 || getMilkLevel() < 92) return;
        if (random.nextFloat() > 0.02f) return;

        dataTracker.set(NURSE_POSE, POSE_SELF_MILK);
        getNavigation().stop();
        setArousal(getArousal() + 0.25f);
        playSound(ModSounds.SELF_MILK, 0.6f, 1.1f);
        selfMilkTicks = 50;
        selfMilkCooldown = 20 * 60;
    }

    private void tickSelfMilk() {
        selfMilkTicks--;
        if (age % 6 == 0) {
            letdownBurst(3);
            playSound(ModSounds.SELF_MILK, 0.5f, 1.1f + random.nextFloat() * 0.1f);
        }
        if (selfMilkTicks <= 0) {
            setMilkLevel(getMilkLevel() - 30);
            dataTracker.set(NURSE_POSE, POSE_IDLE);
            playSound(ModSounds.SATISFIED_SIGH, 1.0f, 1.1f);
        }
    }

    private void letdownBurst(int count) {
        boolean lying = getNursePose() == POSE_NURSE_LYING;
        double x = getX(), y = lying ? getY() + 0.65 : getY() + 1.3, z = getZ();
        Vec3d fwd = lying ? new Vec3d(0, 0.45, 0)
                : Vec3d.fromPolar(-20.0f, bodyYaw).multiply(0.35);
        world.spawnParticles(ModParticles.LETDOWN, x + fwd.x, y, z + fwd.z, count,
                0.15, 0.15, 0.15, 0.02);
    }

    private static String bar(int value, int max) {
        int filled = Math.round((float) value / max * 10);
        StringBuilder sb = new StringBuilder();
        for (int i = 0; i < 10; i++) sb.append(i < filled ? "\u25A0" : "\u25A1");
        return sb.toString();
    }

    @Override
    public boolean isPushable() { return false; }
    @Override
    public boolean cannotDespawn() { return true; }

    @Override
    public void onDeath(DamageSource source) {
        endNursing();
        super.onDeath(source);
    }
}