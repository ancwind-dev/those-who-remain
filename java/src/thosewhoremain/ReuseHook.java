package thosewhoremain;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoZombie;

/** The game uses dead and unloaded zombies again and wipes their target, but not whom they noticed last. */
@Patch(className = "zombie.characters.IsoZombie", methodName = "resetForReuse")
public final class ReuseHook {
    private ReuseHook() {}

    @Patch.OnExit
    public static void exit(@Patch.This IsoZombie zombie) {
        Bodies.reused(zombie);
    }
}
