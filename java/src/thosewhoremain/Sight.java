package thosewhoremain;

import java.util.ArrayList;
import java.util.Iterator;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import zombie.SandboxOptions;
import zombie.characters.IsoPlayer;
import zombie.characters.IsoZombie;
import zombie.characters.Stats;
import zombie.characters.skills.PerkFactory;
import zombie.core.random.Rand;
import zombie.iso.IsoCell;
import zombie.iso.IsoMovingObject;
import zombie.iso.IsoWorld;
import zombie.iso.LightingJNI;
import zombie.iso.LosUtil;

/**
 * Zombies and a body: they get the same chance to notice it as the player, by the game's own rules and so by its
 * sandbox. Zombies that other mods have put to sleep (Hivelight) or play as people (Bandits, A-Life) are left alone.
 */
final class Sight {
    /** isTargetVisible: as far as this. */
    private static final double SIGHT_TILES = 16;
    /** As far as this a zombie may notice a body, and the line between them is looked up so often. */
    private static final double VIEW_TILES = 20;
    private static final long VIEW_MS = 200;
    /** A zombie that wants somebody else is written about only this close. */
    private static final double CLOSE_TILES = 4;

    private Sight() {}

    /** Every update of the body. */
    static void feed(Npc n, IsoPlayer body) {
        // Every zombie after the body adds one per update; updateLOS, which a body skips, starts the count over
        Stats stats = body.getStats();
        stats.setLastNumberChasingZombies(stats.numChasingZombies);
        stats.numChasingZombies = 0;
        show(n, body);
    }

    /**
     * What IsoPlayer.updateLOS does for those zombies the player sees or could hear. The game itself decides then, by
     * distance, light, haste, stealth and luck, and it also keeps the memory of those that have noticed.
     */
    private static void show(Npc n, IsoPlayer body) {
        IsoCell cell = IsoWorld.instance.currentCell;
        if (cell == null || body.getCurrentSquare() == null || body.isDead()) {
            n.inView.clear();
            return;
        }
        long now = System.currentTimeMillis();
        if (now >= n.nextView) {
            n.nextView = now + VIEW_MS;
            n.inView.clear();
            for (IsoZombie z : cell.getZombieList()) {
                if (distSq(z, body) < VIEW_TILES * VIEW_TILES && isEnemy(z, body) && sees(cell, body, z)) n.inView.add(z);
            }
        }
        if (n.inView.isEmpty()) return;
        double cone = -LightingJNI.calculateVisionCone(body);
        double near = body.getDetectionRange();
        for (IsoZombie z : n.inView) {
            if (z.isDead() || z.getCurrentSquare() == null) continue;
            double dx = z.getX() - body.getX();
            double dy = z.getY() - body.getY();
            double d = Math.hypot(dx, dy);
            if (d < near || dx * body.getForwardDirectionX() + dy * body.getForwardDirectionY() >= cone * d) {
                body.TestZombieSpotPlayer(z);
                Watch.shown(z);
            }
        }
    }

    /**
     * The body has left the world: no zombie may go on with it. A bite lands on the target the zombie remembers, and the
     * game crashes when that one stands nowhere (AttackState -> BodyDamage.UpdateBoredom). "Spotted last" goes too,
     * out of it the zombie would pick the same target again.
     */
    static void forget(IsoPlayer body) {
        IsoCell cell = IsoWorld.instance.currentCell;
        if (cell == null) return;
        for (IsoZombie z : cell.getZombieList()) {
            if (z.spottedLast == body) z.spottedLast = null;
            if (z.getEatBodyTarget() == body) z.setEatBodyTarget(null, false);
            if (z.getTarget() == body) z.setTarget(null);
        }
    }

    /** Zombies that still want a living player's body that stands nowhere: must be 0, see forget. */
    static int strays() {
        IsoCell cell = IsoWorld.instance.currentCell;
        int found = 0;
        if (cell != null) for (IsoZombie z : cell.getZombieList()) if (gone(z.getTarget()) || gone(z.spottedLast)) found++;
        return found;
    }

    private static boolean gone(IsoMovingObject who) {
        return who instanceof IsoPlayer p && !p.isDead() && p.getCurrentSquare() == null;
    }

    static boolean targetVisible(IsoZombie z, IsoPlayer body) {
        IsoCell cell = IsoWorld.instance.currentCell;
        return cell != null && z.getCurrentSquare() != null && body.getCurrentSquare() != null
            && distSq(z, body) < SIGHT_TILES * SIGHT_TILES && sees(cell, z, body);
    }

    /** A few times a second: who is after the body, what has changed about them, and luck with the next tall fence. */
    static int look(Npc n, IsoPlayer body, double radius) {
        IsoCell cell = IsoWorld.instance.currentCell;
        n.chasers = 0;
        if (!body.getCurrentActionContextStateName().startsWith("climb")) rollForWall(body);
        if (cell == null || body.getCurrentSquare() == null || body.isDead()) return 0;
        long now = System.currentTimeMillis();
        for (IsoZombie z : cell.getZombieList()) {
            double d = distSq(z, body);
            if (d > radius * radius || !isEnemy(z, body)) continue;
            boolean after = z.getTarget() == body;
            if (after) n.chasers++;
            if (!after && d >= CLOSE_TILES * CLOSE_TILES) continue;
            for (String line : n.known.computeIfAbsent(z, k -> new Changes()).see(doing(z, body), now)) {
                n.note(String.format(Locale.ROOT, "%s at %.1f tiles: %s", id(z), Math.sqrt(d), line));
            }
        }
        for (Iterator<Map.Entry<IsoZombie, Changes>> it = n.known.entrySet().iterator(); it.hasNext(); ) {
            Map.Entry<IsoZombie, Changes> e = it.next();
            IsoZombie z = e.getKey();
            if (!z.isDead() && distSq(z, body) <= 400) continue;
            for (String line : e.getValue().rest()) n.note(id(z) + ": " + line);
            it.remove();
        }
        return n.chasers;
    }

    /**
     * Whether a tall fence is mastered: ClimbOverWallState.setParams decides that for real players only, everybody else
     * keeps what was set before, and that is a failure. The same chances here, before the pathfinding climbs one.
     */
    private static void rollForWall(IsoPlayer body) {
        if (SandboxOptions.instance.easyClimbing.getValue()) {
            body.setClimbOverWallStruggle(false);
            body.setClimbOverWallSuccess(true);
            return;
        }
        int ease = body.getClimbingFailChanceInt();
        body.setClimbOverWallStruggle(Rand.NextBool(Math.max(1, ease / 2)));
        body.setClimbOverWallSuccess(ease > 0 ? !Rand.NextBool(ease)
            : Rand.Next(100) <= Math.max(1, body.getPerkLevel(PerkFactory.Perks.Strength)));
    }

    /** The closest zombies, what they do and whom they want, or "". */
    static String threats(IsoPlayer body, double radius) {
        IsoCell cell = IsoWorld.instance.currentCell;
        if (cell == null) return "";
        List<IsoZombie> near = new ArrayList<>();
        for (IsoZombie z : cell.getZombieList()) if (!z.isDead() && distSq(z, body) <= radius * radius) near.add(z);
        near.sort((a, b) -> Double.compare(distSq(a, body), distSq(b, body)));
        StringBuilder out = new StringBuilder();
        for (IsoZombie z : near.subList(0, Math.min(6, near.size()))) {
            if (!out.isEmpty()) out.append("; ");
            out.append(String.format(Locale.ROOT, "%s %.1f tiles, %s", id(z), Math.sqrt(distSq(z, body)), doing(z, body)));
        }
        if (near.size() > 6) out.append("; and ").append(near.size() - 6).append(" more");
        return out.toString();
    }

    /** Short and stable while the zombie lives; the game reuses the objects afterwards. */
    static String id(IsoZombie z) {
        return "z" + System.identityHashCode(z) % 10000;
    }

    /** So many on their feet are this close, whoever they are after. */
    static int standing(IsoPlayer body, double radius) {
        IsoCell cell = IsoWorld.instance.currentCell;
        int found = 0;
        if (cell != null) for (IsoZombie z : cell.getZombieList()) {
            if (distSq(z, body) <= radius * radius && !z.isDead() && isEnemy(z, body) && Math.abs(z.getZ() - body.getZ()) < 0.5f
                && Down.posture(z) == Down.STANDS) found++;
        }
        return found;
    }

    private static double distSq(IsoMovingObject a, IsoMovingObject b) {
        double dx = a.getX() - b.getX();
        double dy = a.getY() - b.getY();
        return dx * dx + dy * dy;
    }

    private static String doing(IsoZombie z, IsoPlayer body) {
        IsoMovingObject t = z.getTarget();
        String who = t == null ? "nobody" : t == body ? "me" : t == IsoPlayer.players[0] ? "the player" : "someone else";
        return z.getCurrentActionContextStateName() + ", wants " + who + (z.isUseless() ? ", useless" : "");
    }

    /** One put to sleep by another mod ("useless") or played by one is not to be woken by us. */
    private static boolean isEnemy(IsoZombie z, IsoPlayer body) {
        return z.getCurrentSquare() != null && !z.isDead() && !z.isUseless() && !z.isReanimatedForGrappleOnly()
            && (int) Math.floor(z.getZ()) == (int) Math.floor(body.getZ())
            && !z.getVariableBoolean("Bandit") && !"true".equals(z.getVariableString("ALifeActor"));
    }

    private static boolean sees(IsoCell cell, IsoMovingObject from, IsoMovingObject to) {
        LosUtil.TestResults r = LosUtil.lineClear(cell,
            (int) Math.floor(from.getX()), (int) Math.floor(from.getY()), (int) Math.floor(from.getZ()),
            (int) Math.floor(to.getX()), (int) Math.floor(to.getY()), (int) Math.floor(to.getZ()), false);
        return r != LosUtil.TestResults.Blocked && r != LosUtil.TestResults.ClearThroughClosedDoor;
    }
}
