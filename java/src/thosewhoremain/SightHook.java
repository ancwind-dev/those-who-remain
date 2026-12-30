package thosewhoremain;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoZombie;

/** "Does the zombie see its target?" is answered by what is on the player's screen: wrong for a body. */
@Patch(className = "zombie.characters.IsoZombie", methodName = "isTargetVisible")
public final class SightHook {
    private SightHook() {}

    @Patch.OnExit
    public static void exit(@Patch.This IsoZombie self, @Patch.Return(readOnly = false) boolean visible) {
        visible = Bodies.targetVisible(self, visible);
    }
}
