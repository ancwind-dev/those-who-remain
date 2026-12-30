package thosewhoremain;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoPlayer;
import zombie.characters.component.AIComponent;

/** The game's own NPC controls: filled in just before it copies them into the body. */
@Patch(className = "zombie.characters.component.AIComponent", methodName = "postUpdatePlayer")
public final class ControlsHook {
    private ControlsHook() {}

    @Patch.OnEnter
    public static void enter(@Patch.This AIComponent self, @Patch.Argument(0) IsoPlayer body) {
        Bodies.controls(self, body);
    }
}
