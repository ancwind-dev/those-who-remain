package thosewhoremain;

import java.util.Locale;
import zombie.CombatManager;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoPlayer;
import zombie.characters.IsoZombie;
import zombie.characters.animals.IsoAnimal;
import zombie.characters.skills.PerkFactory;
import zombie.core.math.PZMath;
import zombie.core.physics.BallisticsController;
import zombie.core.physics.BallisticsTarget;
import zombie.core.physics.Bullet;
import zombie.core.physics.RagdollBodyPart;
import zombie.core.random.Rand;
import zombie.inventory.types.HandWeapon;
import zombie.iso.IsoMovingObject;
import zombie.iso.LosUtil;
import zombie.iso.Vector3;
import zombie.network.fields.hit.HitInfo;

/**
 * Firing a gun. The shot is the game's from the button on: ammunition, noise, a jam (its Lua: ISReloadWeaponAction), the
 * chance to hit and what the bullet does (CombatManager). What an NPC lacks is a mouse. The game sends the bullet through
 * the point on the ground under the cursor, seen from the camera: something h floors above the ground hides the ground
 * 3 h tiles further up on both axes (IsoUtils.XToIso). That point is put where it would be with the cursor on the foe.
 */
final class Shot {
    /** Heights of what is aimed at, in floors: without bones, and above the bone. */
    private static final float CHEST = 0.42f, HEAD = 0.55f, LYING = 0.06f, OVER_CHEST = 0.03f, OVER_HEAD = 0.06f;
    private static final String CHEST_BONE = "Bip01_Spine1", HEAD_BONE = "Bip01_Head";
    private static final Vector3 BONE = new Vector3();
    /** Tiles from the line of fire: who is closer may be hit as well. */
    private static final float BESIDE = 1f;
    /** A bullet finds only who has been in the physics for a step or two; one step is 10 ms: this and TRACKED updates. */
    private static final long TRACK = 60_000_000L;
    private static final int TRACKED = 4;
    private static final float RISE = 3f;
    /** With so many of a hundred for each level of aiming it goes for the head. */
    private static final int HEADS = 7;

    private Shot() {}

    static HandWeapon gun(IsoPlayer body) {
        return body.getPrimaryHandItem() instanceof HandWeapon w && w.isAimedFirearm() ? w : null;
    }

    /** For the shot to come: at the head or the chest. */
    static void choose(Npc n, IsoPlayer body) {
        n.head = Rand.Next(100) < HEADS * body.getPerkLevel(PerkFactory.Perks.Aiming);
    }

    /** The game has just put the aim of this body to where the player points. */
    static void aim(Npc n, IsoPlayer body, BallisticsController barrel) {
        IsoGameCharacter foe = n.foe;
        if (foe == null || gun(body) == null || !body.isWeaponReady()) return;
        float x = foe.getX(), y = foe.getY(), z = foe.getZ() + (n.head ? HEAD : CHEST);
        Vector3 low = Down.aim(foe, false);
        if (low != null) {
            x = low.x;
            y = low.y;
            z = foe.getZ() + LYING;
        } else if (Down.hasBones(foe)) {
            CombatManager.getBoneWorldPos(foe, n.head ? HEAD_BONE : CHEST_BONE, BONE);
            x = BONE.x;
            y = BONE.y;
            z = BONE.z + (n.head ? OVER_HEAD : OVER_CHEST);
        }
        float h = z * RISE;
        barrel.getIsoAimingPosition().set(x - h, y - h, 0);
        Bullet.updateBallisticsAimReticlePosition(body.getID(), x - h, 0, y - h);
        Hooks.reticle++;
    }

    /**
     * With the gun raised, in every update: puts the foe and whoever stands next to the line of fire into the physics, where
     * the bullet looks for them. The game does it for the one at the keyboard (CombatManager.updateReticle) and drops them
     * again two updates later. Without it a shot finds nobody, however good the aim: 0.2.0.
     */
    static void track(Npc n, IsoPlayer body) {
        IsoGameCharacter foe = n.foe;
        HandWeapon gun = gun(body);
        if (gun == null || foe == null) {
            n.tracked = 0;
            return;
        }
        if (n.tracked++ == 0) n.trackedSince = System.nanoTime();
        float dx = foe.getX() - body.getX(), dy = foe.getY() - body.getY(), far = (float) Math.hypot(dx, dy);
        float range = gun.getMaxRange(body) * gun.getRangeMod(body);
        put(foe);
        if (far < 0.01f) return;
        dx /= far;
        dy /= far;
        for (IsoMovingObject one : body.getCell().getObjectList()) {
            if (one == body || one == foe || !(one instanceof IsoGameCharacter other) || other instanceof IsoAnimal) continue;
            float x = one.getX() - body.getX(), y = one.getY() - body.getY(), along = x * dx + y * dy;
            if (along > 0 && along < range && Math.abs(x * dy - y * dx) < BESIDE && Math.abs(one.getZ() - body.getZ()) < 0.5f) put(other);
        }
    }

    private static void put(IsoGameCharacter one) {
        if (one.isDead() || one.getCurrentSquare() == null || !Down.hasBones(one)) return;
        BallisticsTarget target = one.ensureExistsBallisticsTarget(one);
        if (target != null) target.add();
    }

    /** Can a bullet find them yet? */
    static boolean tracks(Npc n) {
        return n.tracked >= TRACKED && System.nanoTime() - n.trackedSince > TRACK;
    }

    /** So many of a hundred shots would hit now. -1: too far, on another floor, or something is in between. */
    static double chance(IsoPlayer body, IsoGameCharacter foe) {
        HandWeapon gun = gun(body);
        if (gun == null || foe == null || foe.getCurrentSquare() == null || Math.abs(body.getZ() - foe.getZ()) >= 0.5f) return -1;
        float far = (float) Math.hypot(foe.getX() - body.getX(), foe.getY() - body.getY());
        if (far > gun.getMaxRange(body) * gun.getRangeMod(body)) return -1;
        LosUtil.TestResults seen = LosUtil.lineClear(body.getCell(), PZMath.fastfloor(body.getX()), PZMath.fastfloor(body.getY()),
            PZMath.fastfloor(body.getZ()), PZMath.fastfloor(foe.getX()), PZMath.fastfloor(foe.getY()), PZMath.fastfloor(foe.getZ()), false);
        if (seen == LosUtil.TestResults.Blocked || seen == LosUtil.TestResults.ClearThroughClosedDoor) return -1;
        if (foe.isTransparentWallTo(body) && !gun.canAttackPierceTransparentWall(body, gun)) return -1;
        return CombatManager.getInstance().calculateHitChanceData(body, gun, foe, far).hitChance();
    }

    static float health(IsoGameCharacter foe) {
        return foe == null ? 0 : foe instanceof IsoZombie z ? z.getHealth() * 100 : foe.getBodyDamage().getOverallBodyHealth();
    }

    static int rounds(HandWeapon gun) {
        return gun.getCurrentAmmoCount() + (gun.haveChamber() && gun.isRoundChambered() ? 1 : 0);
    }

    /** What has become of it: for the journal. */
    static String told(Npc n, IsoPlayer body, HandWeapon gun, float before) {
        IsoGameCharacter foe = n.foe;
        StringBuilder out = new StringBuilder(String.format(Locale.ROOT, "shot %d", n.strikes));
        boolean met = false;
        for (HitInfo hit : body.getHitInfoList()) {
            IsoMovingObject who = hit.getObject();
            if (who == null) continue;
            if (who == foe) met = true;
            BallisticsController barrel = body.getBallisticsController();
            int part = who instanceof IsoGameCharacter && barrel != null ? barrel.getCachedTargetedBodyPart(((IsoGameCharacter) who).getID()) : -1;
            RagdollBodyPart[] parts = RagdollBodyPart.values();
            out.append(who == foe ? ", on the foe" : ", on somebody else").append(String.format(Locale.ROOT, " with %d of 100", hit.chance))
                .append(part >= 0 && part < parts.length ? ", aimed at " + parts[part] : "");
        }
        if (!met && foe != null) {
            out.append(String.format(Locale.ROOT, ", the foe is not in the line, at %.2f tiles", Math.hypot(foe.getX() - body.getX(), foe.getY() - body.getY())));
        }
        if (foe != null) out.append(String.format(Locale.ROOT, "; its health %.0f -> %.0f%s", before, health(foe), foe.isDead() ? ", dead" : ""));
        return out.append(String.format(Locale.ROOT, "; %d rounds left%s", rounds(gun), gun.isJammed() ? ", jammed" : "")).toString();
    }
}
