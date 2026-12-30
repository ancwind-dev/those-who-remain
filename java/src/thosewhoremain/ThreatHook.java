package thosewhoremain;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoPlayer;

/** As MusicHook; being the last step every update of a body reaches, it also arranges for updateLOS to be left out. */
@Patch(className = "zombie.characters.IsoPlayer", methodName = "updateMusicThreatStatuses")
public final class ThreatHook {
    private ThreatHook() {}

    @Patch.OnEnter(skipOn = true)
    public static boolean enter(@Patch.This IsoPlayer self) {
        return Bodies.skipThreat(self);
    }
}
