package thosewhoremain;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.component.CharacterInputComponent;

/**
 * A blow at the ground is a matter of the player's option "auto prone attack", or of a key held down. A body that wants to
 * strike one on the ground holds that key: what it can do does not depend on the options of whoever plays.
 */
@Patch(className = "zombie.characters.component.CharacterInputComponent", methodName = "isManualFloorAtkButtonDown")
public final class FloorKeyHook {
    private FloorKeyHook() {}

    @Patch.OnExit
    public static void exit(@Patch.This CharacterInputComponent self, @Patch.Return(readOnly = false) boolean down) {
        down = Bodies.floorKey(self, down);
    }
}
