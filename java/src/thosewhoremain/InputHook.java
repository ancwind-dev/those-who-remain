package thosewhoremain;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.component.CharacterInputComponent;

/** The keyboard belongs to the player: a body would crouch, open and shout along with them. */
@Patch(className = "zombie.characters.component.CharacterInputComponent", methodName = "isParentAllowedKeyboardInput")
public final class InputHook {
    private InputHook() {}

    @Patch.OnExit
    public static void exit(@Patch.This CharacterInputComponent self, @Patch.Return(readOnly = false) boolean allowed) {
        allowed = Bodies.keyboardAllowed(self, allowed);
    }
}
