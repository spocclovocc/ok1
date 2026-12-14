# ===== Wet Nurses mod auto-assembler =====
$root = $PSScriptRoot
$java = Join-Path $root 'src/main/java'
$res  = Join-Path $root 'src/main/resources'

# Clean out template example code
Remove-Item -Recurse -Force (Join-Path $java 'com') -ErrorAction SilentlyContinue
Remove-Item -Recurse -Force (Join-Path $res  'assets') -ErrorAction SilentlyContinue
Get-ChildItem $res -Filter '*.mixins.json' -ErrorAction SilentlyContinue | Remove-Item -Force

function WF([string]$rel, [string]$content) {
  $p = Join-Path $root $rel
  New-Item -ItemType Directory -Force -Path (Split-Path $p -Parent) | Out-Null
  [IO.File]::WriteAllText($p, $content, (New-Object System.Text.UTF8Encoding $false))
  Write-Host "created  $rel"
}

WF 'src/main/java/com/example/wetnurses/WetNurses.java' @'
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
'@

WF 'src/main/java/com/example/wetnurses/WetNurseEntity.java' @'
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
'@

WF 'src/main/java/com/example/wetnurses/sound/ModSounds.java' @'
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
'@

WF 'src/main/java/com/example/wetnurses/particle/ModParticles.java' @'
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
'@

WF 'src/main/java/com/example/wetnurses/particle/LetdownParticleType.java' @'
package com.example.wetnurses.particle;

import net.minecraft.particle.SimpleParticleType;

public class LetdownParticleType extends SimpleParticleType {
    public LetdownParticleType() {
        super(false);
    }
}
'@

WF 'src/main/java/com/example/wetnurses/net/StylePayload.java' @'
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
'@

WF 'src/main/java/com/example/wetnurses/net/OpenStyleScreenPayload.java' @'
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
'@

WF 'src/main/java/com/example/wetnurses/client/WetNursesClient.java' @'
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
'@

WF 'src/main/java/com/example/wetnurses/client/WetNurseModel.java' @'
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
'@

WF 'src/main/java/com/example/wetnurses/client/WetNurseSkinCache.java' @'
package com.example.wetnurses.client;

import com.example.wetnurses.WetNurses;
import net.minecraft.client.MinecraftClient;
import net.minecraft.client.texture.NativeImage;
import net.minecraft.client.texture.NativeImageBackedTexture;
import net.minecraft.util.Identifier;

import java.util.HashMap;
import java.util.Map;

public final class WetNurseSkinCache {

    private static final Map<Long, Identifier> CACHE = new HashMap<>();

    private WetNurseSkinCache() {}

    public static Identifier get(int skin, int hair, int outfit) {
        long key = ((long) (skin & 0xFFFFFF) << 40)
                 | ((long) (hair & 0xFFFFFF) << 20)
                 | (outfit & 0xFFFFFFL);
        return CACHE.computeIfAbsent(key, k -> generate(skin, hair, outfit));
    }

    private static Identifier generate(int skin, int hair, int outfit) {
        NativeImage img = new NativeImage(64, 64, true);

        fill(img, 0, 0, 32, 16, skin);
        fill(img, 16, 16, 40, 32, skin);
        fill(img, 40, 16, 56, 32, skin);
        fill(img, 0, 16, 16, 32, skin);
        fill(img, 0, 32, 16, 48, skin);
        fill(img, 16, 48, 32, 64, skin);

        fill(img, 0, 0, 32, 4, hair);
        fill(img, 0, 4, 4, 12, hair);
        fill(img, 28, 4, 32, 12, hair);
        fill(img, 8, 4, 24, 6, hair);
        img.fillRect(32, 0, 32, 32, 0);

        fill(img, 17, 20, 39, 32, outfit);
        fill(img, 1, 32, 15, 48, outfit);
        fill(img, 17, 48, 31, 64, outfit);
        fill(img, 17, 17, 22, 20, skin);
        fill(img, 34, 17, 39, 20, skin);

        img.setPixelColor(10, 12, 0xFF221111);
        img.setPixelColor(13, 12, 0xFF221111);
        img.setPixelColor(9, 13, 0xFFE89090);
        img.setPixelColor(14, 13, 0xFFE89090);
        img.setPixelColor(11, 14, 0xFFB05555);

        img.setPixelColor(21, 22, darken(skin));
        img.setPixelColor(23, 22, darken(skin));

        Identifier id = Identifier.of(WetNurses.MOD_ID,
                "dynamic/wet_nurse_" + Integer.toHexString(key.hashCode() & 0xFFFFFF));
        MinecraftClient.getInstance().getTextureManager().registerTexture(
                id, new NativeImageBackedTexture(img));
        return id;
    }

    private static void fill(NativeImage img, int x1, int y1, int x2, int y2, int color) {
        img.fillRect(x1, y1, x2 - x1, y2 - y1, color | 0xFF000000);
    }

    private static int darken(int color) {
        int r = (color >> 16) & 0xFF, g = (color >> 8) & 0xFF, b = color & 0xFF;
        return 0xFF000000 | ((r / 2) << 16) | ((g / 2) << 8) | (b / 2);
    }
}
'@

WF 'src/main/java/com/example/wetnurses/client/WetNurseConfigScreen.java' @'
package com.example.wetnurses.client;

import com.example.wetnurses.WetNurseEntity;
import com.example.wetnurses.net.StylePayload;
import net.fabricmc.fabric.api.client.networking.v1.ClientPlayNetworking;
import net.minecraft.client.MinecraftClient;
import net.minecraft.client.gui.DrawContext;
import net.minecraft.client.gui.screen.Screen;
import net.minecraft.client.gui.widget.ButtonWidget;
import net.minecraft.client.gui.widget.SliderWidget;
import net.minecraft.client.gui.widget.TextFieldWidget;
import net.minecraft.text.Text;

public class WetNurseConfigScreen extends Screen {

    private final int entityId;
    private TextFieldWidget nameField;

    private int hairHue = 330, skinHue = 30, outfitHue = 0;
    private float breastScale = 1.0f;

    public WetNurseConfigScreen(int entityId) {
        super(Text.literal("Wet Nurse Styling"));
        this.entityId = entityId;

        WetNurseEntity e = getEntity();
        if (e != null) {
            breastScale = e.getBreastScale();
            hairHue = rgbToHue(e.getHairColor());
            skinHue = rgbToHue(e.getSkinTone());
            outfitHue = rgbToHue(e.getOutfitColor());
        }
    }

    private WetNurseEntity getEntity() {
        var w = MinecraftClient.getInstance().world;
        return w != null && w.getEntityById(entityId) instanceof WetNurseEntity e ? e : null;
    }

    private static int hsvToRgb(int hue, float sat, float val) {
        float h = (hue % 360) / 360.0f;
        int i = (int) (h * 6);
        float f = h * 6 - i;
        float p = val * (1 - sat);
        float q = val * (1 - f * sat);
        float t = val * (1 - (1 - f) * sat);
        float r, g, b;
        switch (i % 6) {
            case 0 -> { r = val; g = t; b = p; }
            case 1 -> { r = q; g = val; b = p; }
            case 2 -> { r = p; g = val; b = t; }
            case 3 -> { r = p; g = q; b = val; }
            case 4 -> { r = t; g = p; b = val; }
            default -> { r = val; g = p; b = q; }
        }
        int ri = (int) (r * 255), gi = (int) (g * 255), bi = (int) (b * 255);
        return (ri << 16) | (gi << 8) | bi;
    }

    private static int rgbToHue(int rgb) {
        float r = ((rgb >> 16) & 0xFF) / 255f;
        float g = ((rgb >> 8) & 0xFF) / 255f;
        float b = (rgb & 0xFF) / 255f;
        float max = Math.max(r, Math.max(g, b));
        float min = Math.min(r, Math.min(g, b));
        if (max == min) return 0;
        float d = max - min;
        float h;
        if (max == r) h = ((g - b) / d + (g < b ? 6 : 0));
        else if (max == g) h = ((b - r) / d + 2);
        else h = ((r - g) / d + 4);
        return (int) (h * 60);
    }

    @Override
    protected void init() {
        int cx = width / 2, y = 40;

        SliderWidget hair = addDrawableChild(new SliderWidget(cx - 100, y, 200, 20, Text.literal("Hair"), 0, 1) {
            @Override protected void updateMessage() { setMessage(Text.literal("Hair hue: " + hairHue + "\u00B0")); }
            @Override protected void applyValue() { hairHue = (int) (value * 359); }
        });
        hair.setValue(hairHue / 359f);
        y += 26;

        SliderWidget skinSlider = addDrawableChild(new SliderWidget(cx - 100, y, 200, 20, Text.literal("Skin"), 0, 1) {
            @Override protected void updateMessage() { setMessage(Text.literal("Skin tone: " + skinHue + "\u00B0")); }
            @Override protected void applyValue() { skinHue = (int) (value * 359); }
        });
        skinSlider.setValue(skinHue / 359f);
        y += 26;

        SliderWidget outfit = addDrawableChild(new SliderWidget(cx - 100, y, 200, 20, Text.literal("Outfit"), 0, 1) {
            @Override protected void updateMessage() { setMessage(Text.literal("Outfit hue: " + outfitHue + "\u00B0")); }
            @Override protected void applyValue() { outfitHue = (int) (value * 359); }
        });
        outfit.setValue(outfitHue / 359f);
        y += 32;

        SliderWidget breast = addDrawableChild(new SliderWidget(cx - 100, y, 200, 20, Text.literal("Bust"), 0, 1) {
            @Override protected void updateMessage() {
                setMessage(Text.literal("Bust size: " + String.format("%.0f%%", breastScale * 100)));
            }
            @Override protected void applyValue() { breastScale = 0.4f + (float) value * 1.6f; }
        });
        breast.setValue((breastScale - 0.4f) / 1.6f);
        y += 32;

        nameField = new TextFieldWidget(textRenderer, cx - 100, y, 200, 20, Text.literal("Name"));
        nameField.setMaxLength(24);
        addDrawableChild(nameField);
        WetNurseEntity e = getEntity();
        if (e != null && e.getCustomName() != null) nameField.setText(e.getCustomName().getString());
        y += 32;

        addDrawableChild(ButtonWidget.builder(Text.literal("Apply"), b -> apply())
                .dimensions(cx - 100, y, 95, 20).build());
        addDrawableChild(ButtonWidget.builder(Text.literal("Done"), b -> close())
                .dimensions(cx + 5, y, 95, 20).build());
    }

    private void apply() {
        int skin = hsvToRgb(skinHue, 0.35f, 0.92f);
        int hair = hsvToRgb(hairHue, 0.45f, 0.85f);
        int outfit = hsvToRgb(outfitHue, 0.40f, 0.96f);
        String name = nameField.getText();
        ClientPlayNetworking.send(new StylePayload(entityId, hair, skin, outfit, breastScale, name));
        close();
    }

    private void close() {
        if (client != null) client.setScreen(null);
    }

    @Override
    public void render(DrawContext context, int mouseX, int mouseY, float delta) {
        super.render(context, mouseX, mouseY, delta);
        context.drawCenteredTextWithShadow(textRenderer, "Wet Nurse Styling", width / 2, 18, 0xFFFFFF);
        context.drawCenteredTextWithShadow(textRenderer,
                "Empty hand: nurse \u00B7 Sneak + empty hand: lie down \u00B7 Styler: this menu",
                width / 2, height - 34, 0x999999);
    }

    @Override
    public boolean shouldPause() { return false; }
}
'@

WF 'src/main/java/com/example/wetnurses/client/particle/LetdownParticle.java' @'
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
'@

WF 'src/main/resources/fabric.mod.json' @'
{
  "schemaVersion": 1,
  "id": "wetnurses",
  "version": "${version}",
  "name": "Wet Nurses",
  "description": "Adds Wet Nurse NPCs that players can breastfeed from.",
  "authors": ["You"],
  "license": "MIT",
  "environment": "*",
  "entrypoints": {
    "main": ["com.example.wetnurses.WetNurses"],
    "client": ["com.example.wetnurses.client.WetNursesClient"]
  },
  "depends": {
    "fabricloader": ">=0.16.0",
    "fabric-api": "*",
    "minecraft": "~1.21.1",
    "java": ">=21"
  }
}
'@

WF 'src/main/resources/assets/wetnurses/lang/en_us.json' @'
{
  "entity.wetnurses.wet_nurse": "Wet Nurse",
  "item.wetnurses.wet_nurse_spawn_egg": "Wet Nurse Spawn Egg",
  "item.wetnurses.nurse_styler": "Nurse Styler",
  "subtitles.wetnurses.nursing_suck": "Nursing",
  "subtitles.wetnurses.letdown": "Milk lets down",
  "subtitles.wetnurses.sigh": "Wet Nurse sighs contentedly",
  "subtitles.wetnurses.self_milk": "Wet Nurse relieves herself"
}
'@

WF 'src/main/resources/assets/wetnurses/sounds.json' @'
{
  "nursing_suck": {
    "subtitle": "subtitles.wetnurses.nursing_suck",
    "sounds": ["minecraft:mob/honey/drink", "minecraft:mob/honey/eat"]
  },
  "letdown_spray": {
    "subtitle": "subtitles.wetnurses.letdown",
    "sounds": ["minecraft:mob/honey/drink"]
  },
  "satisfied_sigh": {
    "subtitle": "subtitles.wetnurses.sigh",
    "sounds": ["minecraft:entity/player/breath"]
  },
  "self_milk": {
    "subtitle": "subtitles.wetnurses.self_milk",
    "sounds": ["minecraft:mob/honey/drink", "minecraft:mob/honey/eat"]
  }
}
'@

WF 'src/main/resources/assets/wetnurses/particles/letdown.json' @'
{
  "textures": ["wetnurses:letdown"]
}
'@

# Generate the 8x8 letdown particle texture automatically
Add-Type -AssemblyName System.Drawing
$pngDir = Join-Path $root 'src/main/resources/assets/wetnurses/textures/particle'
New-Item -ItemType Directory -Force -Path $pngDir | Out-Null
$bmp = New-Object System.Drawing.Bitmap 8, 8
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.Clear([System.Drawing.Color]::Transparent)
$brush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 253, 246, 238))
$g.FillEllipse($brush, 2, 2, 4, 4)
$g.Dispose(); $brush.Dispose()
$bmp.Save((Join-Path $pngDir 'letdown.png'), [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
Write-Host "created  particle texture letdown.png"

# GitHub Actions build recipe
WF '.github/workflows/build.yml' @'
name: Build Wet Nurses Mod

on:
  push:
    branches: [ main ]
  workflow_dispatch:

jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: 21
      - uses: gradle/actions/setup-gradle@v4
      - name: Build
        run: ./gradlew build --no-daemon
      - name: Upload jar
        uses: actions/upload-artifact@v4
        with:
          name: wet-nurses-mod
          path: build/libs/*.jar
'@

Write-Host ""
Write-Host "ALL DONE. Next: upload this whole folder to GitHub (include hidden .github folder!)"
Write-Host "Then: repo page -> Actions tab -> wait for green check -> download 'wet-nurses-mod' artifact."
