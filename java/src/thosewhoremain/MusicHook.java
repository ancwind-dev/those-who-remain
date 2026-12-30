package thosewhoremain;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoPlayer;

/** The soundtrack follows the player's situation, not an NPC's. */
@Patch(className = "zombie.characters.IsoPlayer", methodName = "updateMusicIntensityEvents")
public final class MusicHook {
    private MusicHook() {}

    @Patch.OnEnter(skipOn = true)
    public static boolean enter(@Patch.This IsoPlayer self) {
        return Bodies.skipMusic(self);
    }
}
