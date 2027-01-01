package thosewhoremain;

import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ThreadLocalRandom;
import se.krka.kahlua.vm.KahluaTable;
import zombie.characters.IsoPlayer;
import zombie.characters.SurvivorDesc;
import zombie.characters.WornItems.WornItems;
import zombie.characters.ZombiesStageDefinitions;
import zombie.characterTextures.BloodBodyPartType;
import zombie.core.skinnedmodel.population.BeardStyle;
import zombie.core.skinnedmodel.population.BeardStyles;
import zombie.core.skinnedmodel.population.HairStyle;
import zombie.core.skinnedmodel.population.HairStyles;
import zombie.core.skinnedmodel.population.OutfitManager;
import zombie.core.skinnedmodel.population.VoiceStyle;
import zombie.core.skinnedmodel.population.VoiceStyles;
import zombie.core.skinnedmodel.visual.HumanVisual;
import zombie.core.skinnedmodel.visual.ItemVisuals;
import zombie.inventory.InventoryItem;
import zombie.inventory.InventoryItemFactory;
import zombie.inventory.types.Clothing;

/**
 * How a survivor looks and sounds. What to put on is chosen in Wardrobe.lua, piece by piece; some wear the game's own outfits
 * for survivors, in the version the game has for the age of this world, so that mods that change these change our people too.
 */
final class Look {
    private Look() {}

    /** A descriptor speaks with a woman's voice unless told otherwise; the choice is the one of character creation. */
    static void voice(SurvivorDesc desc, boolean female) {
        desc.setVoicePrefix(female ? "VoiceFemale" : "VoiceMale");
        desc.setVoicePitch(ThreadLocalRandom.current().nextInt(-30, 31));   // the game's slider goes from -100 to 100
        if (VoiceStyles.instance == null) return;
        List<VoiceStyle> fitting = new ArrayList<>();
        for (VoiceStyle style : VoiceStyles.instance.styles) {
            // The list also holds a nameless one without any sounds
            if (style.prefix == null || style.prefix.isEmpty() || style.name == null || style.name.isEmpty()) continue;
            if (style.bodyTypeDefault == (female ? 1 : 2)) fitting.add(style);
        }
        if (fitting.isEmpty()) return;
        VoiceStyle style = fitting.get(ThreadLocalRandom.current().nextInt(fitting.size()));
        desc.setVoicePrefix(style.prefix);
        desc.setVoiceType(style.voiceType);
    }

    /** The outfit for the age of this world, e.g. "Survivalist02" becomes "Survivalist02_Late". */
    static String forNow(String outfit) {
        String now = ZombiesStageDefinitions.instance.getAdvancedOutfitName(outfit);
        return now == null || now.isEmpty() ? outfit : now;
    }

    /** Puts on that outfit as real clothes, instead of what was worn; false when the game has no such outfit. */
    static boolean dress(IsoPlayer body, String outfit) {
        OutfitManager all = OutfitManager.instance;
        if (all == null || (body.isFemale() ? all.FindFemaleOutfit(outfit) : all.FindMaleOutfit(outfit)) == null) return false;
        // IsoPlayer.dressInNamedOutfit makes real clothes of it for a local player only: the same steps here
        ItemVisuals visuals = new ItemVisuals();
        body.getHumanVisual().dressInNamedOutfit(outfit, visuals);
        WornItems worn = body.getWornItems();
        List<InventoryItem> before = new ArrayList<>();
        for (int i = 0; i < worn.size(); i++) before.add(worn.getItemByIndex(i));
        for (InventoryItem item : before) body.getInventory().Remove(item);
        worn.setFromItemVisuals(visuals);
        worn.addItemsToItemContainer(body.getInventory());
        body.onWornItemsChanged();
        return true;
    }

    /** Instead of what was worn: these, one after the other. What has no room beside a later one is gone. Returns the names of what could not be put on. */
    static String dressIn(IsoPlayer body, KahluaTable names) {
        WornItems worn = body.getWornItems();
        List<InventoryItem> before = new ArrayList<>();
        for (int i = 0; i < worn.size(); i++) before.add(worn.getItemByIndex(i));
        worn.clear();
        for (InventoryItem item : before) body.getInventory().Remove(item);
        List<InventoryItem> put = new ArrayList<>();
        StringBuilder missing = new StringBuilder();
        for (int i = 1; i <= names.len(); i++) {
            String name = String.valueOf(names.rawget((double) i));
            InventoryItem item = InventoryItemFactory.CreateItem(name);
            if (item == null || item.getBodyLocation() == null && item.canBeEquipped() == null) {
                missing.append(missing.isEmpty() ? "" : " ").append(name);
                continue;
            }
            putOn(body, item);
            put.add(item);
        }
        for (InventoryItem item : put) if (!worn.contains(item)) body.getInventory().Remove(item);
        body.onWornItemsChanged();
        return missing.toString();
    }

    private static final int[] SHAVES = {55, 30, 15, 10}, CROPS = {70, 50, 35, 30};
    private static final float[] GRIME = {0.1f, 0.3f, 0.5f, 0.7f};

    /** Hair and beard as they are after so long (stage 1 to 4) without a barber, and skin that has not seen much water. wild: spikes and the like. */
    static void groom(IsoPlayer body, int stage, boolean wild) {
        ThreadLocalRandom random = ThreadLocalRandom.current();
        HumanVisual visual = body.getHumanVisual();
        int at = Math.max(0, Math.min(3, stage - 1));
        if (HairStyles.instance != null) {
            List<String> fitting = new ArrayList<>();
            boolean crops = random.nextInt(100) < CROPS[at];
            for (HairStyle style : body.isFemale() ? HairStyles.instance.getAllFemaleStyles() : HairStyles.instance.getAllMaleStyles()) {
                if (style.getName().isEmpty() || style.isNoChoose()) continue;
                boolean odd = style.getName().contains("Mohawk") || style.getName().contains("Spike");
                if (odd == wild && (wild || crops || style.getLevel() >= 2)) fitting.add(style.getName());
            }
            if (!fitting.isEmpty()) visual.setHairModel(fitting.get(random.nextInt(fitting.size())));
        }
        if (!body.isFemale() && BeardStyles.instance != null) {
            List<String> fitting = new ArrayList<>();
            for (BeardStyle style : BeardStyles.instance.getAllStyles()) {
                if (!style.getName().isEmpty() && style.getLevel() <= at + 1 && style.getLevel() >= at) fitting.add(style.getName());
            }
            visual.setBeardModel(fitting.isEmpty() || random.nextInt(100) < SHAVES[at] ? "" : fitting.get(random.nextInt(fitting.size())));
        }
        for (int i = 0; i < BloodBodyPartType.MAX.index(); i++) visual.setDirt(BloodBodyPartType.FromIndex(i), random.nextFloat() * GRIME[at]);
        body.resetModelNextFrame();
    }

    /** One more piece, put on as ISWearClothing does; the number as in Bodies.equip: the player's quick slots are not ours. */
    static void putOn(IsoPlayer body, InventoryItem item) {
        if (item.getContainer() != body.getInventory()) body.getInventory().AddItem(item);
        int index = body.playerIndex;
        body.playerIndex = Bodies.INSIDE;
        try {
            body.setWornItem(item instanceof Clothing || item.getBodyLocation() != null ? item.getBodyLocation() : item.canBeEquipped(), item);
        } finally {
            body.playerIndex = index;
        }
    }

    /** Nobody has clean clothes any more: so many spots of dirt and blood on each piece, at most, and a hole in so many of a hundred. */
    static void wearOut(IsoPlayer body, int dirt, int blood, int holes) {
        ThreadLocalRandom random = ThreadLocalRandom.current();
        WornItems worn = body.getWornItems();
        for (int i = 0; i < worn.size(); i++) {
            // A belt covers nothing, and the game cannot make that dirty: it throws (Kin 0.0.27)
            if (!(worn.getItemByIndex(i) instanceof Clothing c) || c.getCoveredParts().isEmpty()) continue;
            for (int n = random.nextInt(dirt + 1); n > 0; n--) c.addRandomDirt();
            for (int n = random.nextInt(blood + 1); n > 0; n--) c.addRandomBlood();
            if (random.nextInt(100) < holes) c.addRandomHole();
        }
        body.resetModelNextFrame();
    }
}
