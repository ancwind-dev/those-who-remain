package thosewhoremain;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoGameCharacter;
import zombie.iso.objects.IsoWindow;

/** The arms have pushed the window up: the game opens it only when they belong to a real player. */
@Patch(className = "zombie.ai.states.OpenWindowState", methodName = "onSuccess")
public final class WindowOpenHook {
    private WindowOpenHook() {}

    @Patch.OnExit
    public static void exit(@Patch.Argument(0) IsoGameCharacter owner, @Patch.Argument(1) IsoWindow window) {
        Bodies.windowOpened(owner, window);
    }
}
