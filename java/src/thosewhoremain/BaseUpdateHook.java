package thosewhoremain;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoGameCharacter;

/** The part of a body's update shared by all characters; runs right after the place of updateLOS. */
@Patch(className = "zombie.characters.IsoGameCharacter", methodName = "update")
public final class BaseUpdateHook {
    private BaseUpdateHook() {}

    @Patch.OnEnter
    public static void enter(@Patch.This IsoGameCharacter self) {
        Bodies.baseUpdate(self);
    }
}
