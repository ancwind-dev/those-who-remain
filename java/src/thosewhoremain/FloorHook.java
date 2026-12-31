package thosewhoremain;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.CombatManager;
import zombie.characters.IsoLivingCharacter;
import zombie.inventory.types.HandWeapon;
import zombie.iso.IsoMovingObject;

/** A blow at somebody on the ground: for a player the game looks what is in front of the foot or the weapon, for an NPC it tosses a coin. */
@Patch(className = "zombie.CombatManager", methodName = "calculateHitData")
public final class FloorHook {
    private FloorHook() {}

    @Patch.OnExit
    public static void exit(@Patch.Argument(0) IsoLivingCharacter by, @Patch.Argument(1) HandWeapon weapon,
            @Patch.Argument(2) IsoMovingObject target, @Patch.Return(readOnly = false) CombatManager.HitData data) {
        data = Bodies.floorHit(by, weapon, target, data);
    }
}
