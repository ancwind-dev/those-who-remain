package thosewhoremain;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoPlayer;

/** With a gun raised the game turns every player to where the mouse points, an NPC too: ours look at their foe. */
@Patch(className = "zombie.characters.IsoPlayer", methodName = "setAngleFromAim")
public final class AimHook {
    private AimHook() {}

    @Patch.OnEnter(skipOn = true)
    public static boolean enter(@Patch.This IsoPlayer self) {
        return Bodies.aimsItself(self);
    }
}
