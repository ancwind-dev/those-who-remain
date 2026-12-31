package thosewhoremain;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoGameCharacter;

/** The chance to hit depends on the light, read by the number of the player: under the number of our bodies it is always night. */
@Patch(className = "zombie.CombatManager", methodName = "calculateHitChanceData")
public final class ChanceHook {
    private ChanceHook() {}

    @Patch.OnEnter
    public static void enter(@Patch.Argument(0) IsoGameCharacter by) {
        Bodies.chanceBegins(by);
    }

    @Patch.OnExit(onThrowable = Throwable.class)
    public static void exit(@Patch.Argument(0) IsoGameCharacter by) {
        Bodies.chanceEnds(by);
    }
}
