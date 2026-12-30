package thosewhoremain;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoGameCharacter;

/** A weapon cuts through the air: the game lets it be heard only from a real player. */
@Patch(className = "zombie.ai.states.SwipeStatePlayer", methodName = "OnAnimEvent_PlaySwingSound")
public final class SwingHook {
    private SwingHook() {}

    @Patch.OnExit
    public static void exit(@Patch.Argument(0) IsoGameCharacter by, @Patch.Argument(1) String sound) {
        Bodies.swingHeard(by, sound);
    }
}
