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