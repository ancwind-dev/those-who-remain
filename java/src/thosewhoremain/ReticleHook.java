package thosewhoremain;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.core.physics.BallisticsController;

/** A bullet goes to where the mouse of the player points, whoever has fired it: for ours the aim is put on their foe. */
@Patch(className = "zombie.core.physics.BallisticsController", methodName = "update")
public final class ReticleHook {
    private ReticleHook() {}

    @Patch.OnExit
    public static void exit(@Patch.This BallisticsController self) {
        Bodies.aimed(self);
    }
}
