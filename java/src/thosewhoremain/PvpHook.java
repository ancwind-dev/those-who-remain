package thosewhoremain;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.iso.IsoMovingObject;

/** To the game a fight with an NPC is one between players, and in single player it lets those do each other no harm. */
@Patch(className = "zombie.CombatManager", methodName = "checkPVP")
public final class PvpHook {
    private PvpHook() {}

    @Patch.OnExit
    public static void exit(@Patch.Argument(0) IsoMovingObject from, @Patch.Argument(1) IsoMovingObject to,
        @Patch.Return(readOnly = false) boolean allowed) {
        allowed = Bodies.mayHurt(from, to, allowed);
    }
}
