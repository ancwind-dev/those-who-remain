package thosewhoremain;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoPlayer;

/** One update of a body: index and "the player" globals are saved before and put back after, even if it throws. */
@Patch(className = "zombie.characters.IsoPlayer", methodName = "update")
public final class UpdateHook {
    private UpdateHook() {}

    @Patch.OnEnter
    public static void enter(@Patch.This IsoPlayer self) {
        Bodies.enterUpdate(self);
    }

    @Patch.OnExit(onThrowable = Throwable.class)
    public static void exit(@Patch.This IsoPlayer self) {
        Bodies.exitUpdate(self);
    }
}
