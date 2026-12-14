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