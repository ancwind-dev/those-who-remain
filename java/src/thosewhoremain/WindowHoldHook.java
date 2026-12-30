package thosewhoremain;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoGameCharacter;

/** Every frame of opening a window the game runs updateLOS for whoever does it: that would change the real player's view. */
@Patch(className = "zombie.ai.states.OpenWindowState", methodName = "execute")
public final class WindowHoldHook {
    private WindowHoldHook() {}

    @Patch.OnEnter(skipOn = true)
    public static boolean enter(@Patch.Argument(0) IsoGameCharacter owner) {
        return Bodies.holdsWindow(owner);
    }
}
