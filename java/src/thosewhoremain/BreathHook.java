package thosewhoremain;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoPlayer;

/** The game counts breath before it is told whether a body runs: without this running costs an NPC nothing. */
@Patch(className = "zombie.characters.IsoPlayer", methodName = "updateEndurance")
public final class BreathHook {
    private BreathHook() {}

    @Patch.OnEnter
    public static void enter(@Patch.This IsoPlayer self) {
        Bodies.breathBegins(self);
    }

    @Patch.OnExit(onThrowable = Throwable.class)
    public static void exit(@Patch.This IsoPlayer self) {
        Bodies.breathEnds(self);
    }
}
