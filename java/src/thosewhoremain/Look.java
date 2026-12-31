package thosewhoremain;

import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ThreadLocalRandom;
import zombie.characters.IsoPlayer;
import zombie.characters.SurvivorDesc;
import zombie.characters.WornItems.WornItems;
import zombie.characters.ZombiesStageDefinitions;
import zombie.core.skinnedmodel.population.OutfitManager;
import zombie.core.skinnedmodel.population.VoiceStyle;
import zombie.core.skinnedmodel.population.VoiceStyles;
import zombie.core.skinnedmodel.visual.ItemVisuals;
import zombie.inventory.InventoryItem;
import zombie.inventory.types.Clothing;

/**
 * How a survivor looks and sounds. The clothes are the game's own outfits for survivors, in the version the game has for
 * the age of this world: neat in the first weeks, patched together and armoured a year later. So the look follows the
 * sandbox, and mods that change these outfits change our people too.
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

    /** Nobody has clean clothes any more: so many spots of dirt and blood on each piece, at most. */
    static void wearOut(IsoPlayer body, int dirt, int blood) {
        ThreadLocalRandom random = ThreadLocalRandom.current();
        WornItems worn = body.getWornItems();
        for (int i = 0; i < worn.size(); i++) {
            // A belt covers nothing, and the game cannot make that dirty: it throws (Kin 0.0.27)
            if (!(worn.getItemByIndex(i) instanceof Clothing c) || c.getCoveredParts().isEmpty()) continue;
            for (int n = random.nextInt(dirt + 1); n > 0; n--) c.addRandomDirt();
            for (int n = random.nextInt(blood + 1); n > 0; n--) c.addRandomBlood();
        }
        body.resetModelNextFrame();
    }
}
