package thosewhoremain;

import zombie.CombatManager;
import zombie.audio.parameters.ParameterMeleeHitSurface;
import zombie.characters.BodyDamage.BodyPartType;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoPlayer;
import zombie.characters.IsoZombie;
import zombie.core.random.Rand;
import zombie.core.skinnedmodel.animation.AnimationPlayer;
import zombie.inventory.types.HandWeapon;
import zombie.iso.Vector3;
import zombie.network.fields.hit.AttackVars;

/**
 * Somebody on the ground. A player's blow meets what is in front of the foot or the weapon, the head counts three times;
 * for an NPC the game tosses a coin instead, and its stomp does nothing at all: SwipeStatePlayer.enter marks a blow as a
 * stomp for a real player only, and without the mark CombatManager.isIgnoreHitCountDamage takes it for a shove (0.1.1: 58
 * stomps, not a scratch). Both are made good here by the game's own measures, for zombies and for humans (these since 0.1.5).
 */
final class Down {
    static final String STANDS = "stands", FALLS = "falls", LIES = "lies";

    /** CombatManager.calculateHitData: what is looked for, in this order, and how near. */
    private static final String HEAD = "Bip01_Head", HIPS = "Bip01_Spine";
    private static final String[] LEGS = { "Bip01_L_Calf", "Bip01_R_Calf", "Bip01_L_Foot", "Bip01_R_Foot" };
    private static final float[] LEGS_NEAR = { 0.13f, 0.13f, 0.23f, 0.23f };
    private static final float NEAR = 0.28f;
    /** CombatManager.DoSwingCollisionBoneCheck: how far the foot reaches, and what is added to the length of a weapon. */
    private static final float FOOT = 0.3f, ARM = 0.5f;

    private static final Vector3 BONE = new Vector3();

    private Down() {}

    /** The game strikes at those on their feet or at those on the ground. A zombie that falls is neither, for 1 to 4.5 s. */
    static String posture(IsoGameCharacter foe) {
        if (foe == null) return STANDS;
        if (foe.isProne()) return LIES;
        if (!(foe instanceof IsoZombie zombie)) return STANDS;
        String state = zombie.getCurrentActionContextStateName();
        return state != null && (state.contains("knockeddown") || state.equals("reanimate")) ? FALLS : STANDS;
    }

    /** Where to look and step: to its head, or its hips. Null: go by where it is. */
    static Vector3 aim(IsoGameCharacter foe, boolean hips) {
        return posture(foe) == STANDS || !hasBones(foe) ? null : CombatManager.getBoneWorldPos(foe, hips ? HIPS : HEAD, BONE);
    }

    private static boolean hasBones(IsoGameCharacter foe) {
        AnimationPlayer bones = foe.getAnimationPlayer();
        return bones != null && bones.isReady();
    }

    /** What a blow would meet now: "head", "body", "legs" or "". */
    static String under(IsoPlayer body, IsoGameCharacter foe, boolean foot) {
        return foe == null ? "" : part(body, foe, reach(CombatManager.getInstance().getWeapon(body), foot));
    }

    private static float reach(HandWeapon weapon, boolean foot) {
        return foot || weapon == null ? FOOT : weapon.weaponLength + ARM;
    }

    private static String part(IsoPlayer body, IsoGameCharacter foe, float reach) {
        if (!hasBones(foe)) return "";
        if (meets(body, foe, HEAD, NEAR, reach)) return "head";
        if (meets(body, foe, HIPS, NEAR, reach)) return "body";
        for (int i = 0; i < LEGS.length; i++) if (meets(body, foe, LEGS[i], LEGS_NEAR[i], reach)) return "legs";
        return "";
    }

    private static boolean meets(IsoPlayer body, IsoGameCharacter foe, String bone, float near, float reach) {
        Vector3 at = CombatManager.getBoneWorldPos(foe, bone, BONE);
        for (int i = 1; i <= 10; i++) {
            double x = body.getX() + body.getForwardDirectionX() * reach * i / 10;
            double y = body.getY() + body.getForwardDirectionY() * reach * i / 10;
            if (Math.hypot(at.x - x, at.y - y) < near) return true;
        }
        return false;
    }

    /** From the foot to the nearest one on the ground in front, as the game measures it: a stomp below 0.6. -1: nobody. */
    static double footGap(IsoPlayer body) {
        if (Fight.striking(body)) return -1;
        boolean was = body.isDoShove();
        body.setDoShove(true);
        try {
            CombatManager.getInstance().calculateAttackVars(body);
            AttackVars vars = body.getAttackVars();
            return vars.targetOnGround.getObject() == null ? -1 : vars.targetDistance;
        } finally {
            body.setDoShove(was);
        }
    }

    /** The answer a player would get, in place of the coin. */
    static CombatManager.HitData meets(Npc n, IsoPlayer body, HandWeapon weapon, IsoGameCharacter foe, CombatManager.HitData coin) {
        String part = part(body, foe, reach(weapon, body.isDoShove()));
        n.met = part.isEmpty() ? "nothing" : "the " + part;
        boolean head = part.equals("head");
        if (head) CombatManager.getInstance().splash(foe, weapon, body);     // twice the blood, as for a player
        return new CombatManager.HitData((byte) (head ? Rand.Next(0, 3) + 1 : 0), part.equals("legs"), coin.isIgnoreDamage(),
            coin.isPiercedTargetDamageReduction(), !part.isEmpty(), coin.isMiss());
    }

    /** CombatManager.playHitSound is silent when an NPC hits one on the ground. */
    static void sound(IsoPlayer body, HandWeapon weapon) {
        String sound = weapon.getHitFloorSound();
        if (sound == null || sound.isEmpty()) sound = weapon.getZombieHitSound();
        if (sound == null || sound.isEmpty()) return;
        if (weapon.getSwingSound() != null) body.getEmitter().stopSoundByName(weapon.getSwingSound());
        body.setMeleeHitSurface(ParameterMeleeHitSurface.Material.Body);
        body.getEmitter().playSoundImpl(sound, null);
    }

    /** Pain in hands and arms: CombatManager.getHitDamage takes it off a blow with a weapon, not off a stomp. */
    static double armPain(IsoPlayer body) {
        double pain = 0;
        for (int i = BodyPartType.ToIndex(BodyPartType.Hand_L); i <= BodyPartType.ToIndex(BodyPartType.UpperArm_R); i++) {
            pain += body.getBodyDamage().getBodyParts().get(i).getPain();
        }
        return pain;
    }
}
