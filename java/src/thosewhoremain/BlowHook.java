package thosewhoremain;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.AttackType;
import zombie.ai.states.SwipeStatePlayer;
import zombie.characters.IsoGameCharacter;

/** The weapon has come to where a blow lands: the game looks whom it meets only for a real player. */
@Patch(className = "zombie.ai.states.SwipeStatePlayer", methodName = "OnAnimEvent_AttackCollisionCheck")
public final class BlowHook {
    private BlowHook() {}

    @Patch.OnExit
    public static void exit(@Patch.This SwipeStatePlayer swing, @Patch.Argument(0) IsoGameCharacter by, @Patch.Argument(1) AttackType type) {
        Bodies.blowLands(swing, by, type);
    }
}
