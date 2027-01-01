package thosewhoremain;

import org.joml.Vector3f;
import se.krka.kahlua.vm.KahluaTable;
import zombie.Lua.LuaManager;
import zombie.characters.IsoPlayer;
import zombie.characters.IsoZombie;
import zombie.characters.AttachedItems.AttachedItems;
import zombie.inventory.InventoryItem;
import zombie.inventory.types.HandWeapon;
import zombie.core.textures.ColorInfo;
import zombie.iso.IsoCell;
import zombie.iso.IsoGridSquare;
import zombie.iso.IsoObject;
import zombie.iso.IsoWorld;
import zombie.iso.weather.ClimateManager;
import zombie.vehicles.BaseVehicle;

/**
 * How a body sees and hears another human, the player above all. The same things count as when a zombie looks at the player
 * (IsoZombie.spottedNew): light, distance, direction, haste, stealth, what is in between. But no dice: here it is only
 * said how fast one is noticed, and Senses.lua adds it up.
 */
final class Senses {
    /** Looked straight at in broad daylight, right before its eyes, one who walks is noticed this many times over in a second. */
    private static final double RATE = 4;
    /** Within this cosine it looks straight at it; beyond, up to the edge of what it sees, only this part. */
    private static final double STRAIGHT = 0.8, EDGE = 0.4;
    private static final double STILL = 0.5, RUNS = 1.5, SPRINTS = 2;
    /** Crouching makes one this much harder to notice, before the skill, and from no further than this part of the way. */
    private static final double CROUCHES = 0.35, CROUCHES_FAR = 0.6;
    /** Low things to crouch behind: this part of it remains to be seen. */
    private static final double COVERED = 0.2;
    /** In full darkness this part remains of how far, and of how fast. */
    private static final double DARK_FAR = 0.35, DARK_RATE = 0.1;
    /** Who carries a light can be seen as if by day. */
    private static final double CARRIES_LIGHT = 0.9;
    /** For others than the player the game does not work out the light well: at least this. */
    private static final double OTHERS_LIGHT = 0.5;
    /** Somebody this close is felt without looking. */
    private static final double TOUCH_TILES = 1.2;
    /** As the game does it for zombies: another room, and from inside to outside. */
    private static final double OTHER_ROOM = 1.2, THROUGH_WALL = 1.4;

    private Senses() {}

    /**
     * { rate: a second, 1 is enough to be sure; gap; light: 0 to 1; crouches; covered }. rate 0: it could see it but looks
     * elsewhere, or it is too dark or far. Null: nothing to be seen from here, whichever way it looks.
     * And what anybody can tell by looking at them, for Will.lua: see manner.
     */
    static KahluaTable glimpse(Npc n, IsoPlayer body, IsoPlayer who) {
        IsoCell cell = IsoWorld.instance.currentCell;
        if (cell == null || n == null || who == null || who == body || body.isDead() || who.isDead()) return null;
        IsoGridSquare here = body.getCurrentSquare(), there = who.getCurrentSquare();
        if (here == null || there == null || who.isGhostMode() || who.isInvisible()) return null;
        double dx = who.getX() - body.getX(), dy = who.getY() - body.getY();
        double gap = Math.hypot(dx, dy);
        double most = ClimateManager.getInstance().getViewDistance();
        if (gap > most || Math.abs(who.getZ() - body.getZ()) > 1.5 || !Sight.sees(cell, body, there)) return null;
        BaseVehicle car = who.getVehicle();
        boolean crouches = who.isSneaking() && car == null;
        boolean covered = crouches && gap > TOUCH_TILES && (behindSomething(here, there) || carBetween(cell, body, who));
        boolean lit = who.getTorchStrength() > 0 || car != null && car.getHeadlightsOn();
        double light = light(who, there, lit);
        double far = most * (DARK_FAR + (1 - DARK_FAR) * light) * (crouches ? CROUCHES_FAR : 1);
        double rate = 0;
        double dot = gap < 0.01 ? 1 : (dx * body.getForwardDirectionX() + dy * body.getForwardDirectionY()) / gap;
        if (gap < TOUCH_TILES) rate = crouches && dot < n.cone ? 0.5 : RATE;
        else if (gap < far && dot >= n.cone) {
            rate = RATE * (1 - gap / far) * (DARK_RATE + (1 - DARK_RATE) * light) * (dot >= STRAIGHT ? 1 : EDGE) * haste(who)
                * Math.min(1, body.getWornItemsVisionMultiplier());
            if (crouches) rate *= CROUCHES * who.getSneakSpotMod() * (covered ? COVERED : 1);
        }
        KahluaTable one = LuaManager.platform.newTable();
        one.rawset("rate", rate);
        one.rawset("gap", gap);
        one.rawset("light", light);
        one.rawset("crouches", crouches);
        one.rawset("covered", covered);
        if (rate > 0) manner(one, n, body, who, dx, dy, gap);
        return one;
    }

    /**
     * faces: 1 looks straight at the body, -1 turns its back; fx, fy: where to; aims: a weapon raised; lies; arms: "gun", "weapon" or
     * "nothing" in the hands, or "gun away", "weapon away" on the back or the belt; bag: on the back; busy: so many of the
     * zombies the body sees are after them.
     */
    private static void manner(KahluaTable one, Npc n, IsoPlayer body, IsoPlayer who, double dx, double dy, double gap) {
        double fx = who.getForwardDirectionX(), fy = who.getForwardDirectionY();
        one.rawset("faces", gap < 0.01 ? 1 : -(dx * fx + dy * fy) / gap);
        one.rawset("fx", fx);
        one.rawset("fy", fy);
        one.rawset("aims", who.isAiming());
        one.rawset("lies", who.isOnFloor());
        String arms = weapon(who.getPrimaryHandItem());
        if (arms.isEmpty()) {
            AttachedItems hung = who.getAttachedItems();
            for (int i = 0; hung != null && i < hung.size(); i++) {
                String hangs = weapon(hung.getItemByIndex(i));
                if (hangs.equals("gun") || arms.isEmpty()) arms = hangs;
            }
            arms = arms.isEmpty() ? "nothing" : arms + " away";
        }
        one.rawset("arms", arms);
        one.rawset("bag", who.getClothingItem_Back() != null);
        int busy = 0;
        for (IsoZombie z : n.inView) if (!z.isDead() && z.getTarget() == who) busy++;
        one.rawset("busy", (double) busy);
    }

    private static String weapon(InventoryItem item) {
        if (!(item instanceof HandWeapon w) || w.isBroken()) return "";
        return w.isRanged() && w.isAimedFirearm() ? "gun" : "weapon";
    }

    private static double light(IsoPlayer who, IsoGridSquare there, boolean lit) {
        ColorInfo info = there.getLightInfo(0);
        double light = info == null ? 1 : Math.max(0, Math.min(1, (info.r + info.g + info.b) / 3));
        if (who != IsoPlayer.players[0]) light = Math.max(light, OTHERS_LIGHT);
        return lit ? Math.max(light, CARRIES_LIGHT) : light;
    }

    private static double haste(IsoPlayer who) {
        if (who.getVehicle() != null || who.isSprinting()) return SPRINTS;
        return who.isRunning() ? RUNS : who.isPlayerMoving() ? 1 : STILL;
    }

    /** A low fence, a hedge, a counter: on its square or the next one, on the side the body looks from. */
    static boolean behindSomething(IsoGridSquare here, IsoGridSquare there) {
        int dx = here.getX() - there.getX(), dy = here.getY() - there.getY();
        int sx = Math.abs(dx) >= Math.abs(dy) ? Integer.signum(dx) : 0, sy = sx == 0 ? Integer.signum(dy) : 0;
        if (sx == 0 && sy == 0) return false;
        IsoGridSquare next = there.getCell().getGridSquare(there.getX() + sx, there.getY() + sy, there.getZ());
        if (next == null || next == here) return false;
        // A fence stands on the north or west edge of its square
        IsoGridSquare edge = sx + sy > 0 ? next : there;
        if (sy != 0 ? edge.has(zombie.iso.SpriteDetails.IsoFlagType.HoppableN) : edge.has(zombie.iso.SpriteDetails.IsoFlagType.HoppableW)) return true;
        for (int i = 0; i < next.getObjects().size(); i++) {
            IsoObject o = next.getObjects().get(i);
            if (o.getSprite() != null && o.getSprite().getProperties().has(zombie.iso.SpriteDetails.IsoFlagType.solidtrans)) return true;
        }
        return false;
    }

    private static boolean carBetween(IsoCell cell, IsoPlayer body, IsoPlayer who) {
        Vector3f from = new Vector3f(who.getX(), who.getY(), who.getZ() + 0.1f), to = new Vector3f(body.getX(), body.getY(), body.getZ() + 0.1f);
        Vector3f at = new Vector3f();
        for (BaseVehicle car : cell.getVehicles()) if (car.getIntersectPoint(from, to, at) != null) return true;
        return false;
    }

    /** As WorldSoundManager.getBiggestSoundZomb reckons it for zombies with normal ears. 0: not at all, 1: right beside it. */
    static double hears(IsoPlayer body, double x, double y, double z, double radius) {
        IsoCell cell = IsoWorld.instance.currentCell;
        IsoGridSquare here = body.getCurrentSquare();
        if (cell == null || here == null || body.isDead()) return 0;
        double far = radius * Math.min(1, body.getWornItemsHearingMultiplier());
        if (far <= 0) return 0;
        double dx = x + 0.5 - body.getX(), dy = y + 0.5 - body.getY(), dz = (z - Math.floor(body.getZ())) * 3;
        double part = (dx * dx + dy * dy + dz * dz) / (far * far);
        IsoGridSquare there = cell.getGridSquare((int) x, (int) y, (int) z);
        if (there != null && there.getRoom() != here.getRoom()) {
            part *= OTHER_ROOM;
            if (there.getRoom() == null || here.getRoom() == null) part *= THROUGH_WALL;
        }
        return Math.max(0, Math.min(1, 1 - part));
    }
}
