package thosewhoremain;

import java.lang.reflect.Field;
import java.util.ArrayList;
import java.util.Iterator;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import se.krka.kahlua.vm.KahluaTable;
import zombie.Lua.LuaManager;
import zombie.SandboxOptions;
import zombie.ai.State;
import zombie.ai.states.ClimbThroughWindowState;
import zombie.ai.states.LungeState;
import zombie.ai.states.PathFindState;
import zombie.ai.states.ThumpState;
import zombie.ai.states.WalkTowardState;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoPlayer;
import zombie.characters.IsoZombie;
import zombie.characters.Stats;
import zombie.characters.skills.PerkFactory;
import zombie.core.random.Rand;
import zombie.iso.IsoCell;
import zombie.iso.IsoGridSquare;
import zombie.iso.IsoMovingObject;
import zombie.iso.IsoWorld;
import zombie.iso.LightingJNI;
import zombie.iso.LosUtil;
import zombie.iso.areas.IsoBuilding;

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
    /** With time sped up that is every frame: no more often than this by the clock on the wall. */
    private static final long VIEW_REAL_MS = 30;
    /** A zombie that wants somebody else is written about only this close. */
    private static final double CLOSE_TILES = 4;
    /** One that is after somebody groans and stamps: heard so near without being seen, and a running one from further away. */
    private static final double HEARD_TILES = 4, HEARD_RUNNING_TILES = 8;

    private static final Field LUMA = eased("lumaInvertedLerp"), WIDTH = eased("visionConeLerp");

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
        long now = Clock.millis(), real = System.currentTimeMillis();
        if (now >= n.nextView && real - n.viewedAt >= VIEW_REAL_MS) {
            n.nextView = now + VIEW_MS;
            n.viewedAt = real;
            n.inView.clear();
            for (IsoZombie z : cell.getZombieList()) {
                if (distSq(z, body) < VIEW_TILES * VIEW_TILES && isEnemy(z, body) && sees(cell, body, z)) n.inView.add(z);
            }
        }
        double cone = n.cone = cone(n, body);
        if (n.inView.isEmpty()) return;
        double near = body.getDetectionRange();
        for (IsoZombie z : n.inView) {
            if (z.isDead() || z.getCurrentSquare() == null) continue;
            if (inSight(body, z, cone, near)) {
                body.TestZombieSpotPlayer(z);
                Watch.shown(z);
            }
        }
    }

    /**
     * The game eases the width of the view from frame to frame, in two values there is only one of each: the player's. Each
     * body has its own, put in their place for the moment. (Before 0.3.0 a body looked with the player's eyes and
     * narrowed or widened the player's view with its own light.)
     */
    private static double cone(Npc n, IsoPlayer body) {
        if (LUMA == null || WIDTH == null) return -LightingJNI.calculateVisionCone(body);
        try {
            float luma = LUMA.getFloat(null), width = WIDTH.getFloat(null);
            LUMA.setFloat(null, n.luma);
            WIDTH.setFloat(null, n.width);
            try {
                return -LightingJNI.calculateVisionCone(body);
            } finally {
                n.luma = LUMA.getFloat(null);
                n.width = WIDTH.getFloat(null);
                LUMA.setFloat(null, luma);
                WIDTH.setFloat(null, width);
            }
        } catch (IllegalAccessException e) {
            return -LightingJNI.calculateVisionCone(body);
        }
    }

    private static Field eased(String name) {
        try {
            Field f = LightingJNI.class.getDeclaredField(name);
            f.setAccessible(true);
            return f;
        } catch (ReflectiveOperationException | RuntimeException e) {
            Log.error("the game has no " + name + " any more: NPCs look with the player's eyes", e);
            return null;
        }
    }

    /** Before its eyes, or so near that a player would know without looking. */
    private static boolean inSight(IsoPlayer body, IsoZombie z, double cone, double near) {
        double dx = z.getX() - body.getX();
        double dy = z.getY() - body.getY();
        double d = Math.hypot(dx, dy);
        return d < near || dx * body.getForwardDirectionX() + dy * body.getForwardDirectionY() >= cone * d;
    }

    /**
     * The zombies the body itself knows of at this moment, for its head (Head.lua): what it sees, or hears close behind.
     * Never one behind a wall or a shut door. A list of { z, gap, me: is after this body, speed: 1 runs, 2 fast, 3 slow, stands,
     * inside: in the same house, thumps: busy beating on something }.
     */
    static KahluaTable noticed(Npc n, IsoPlayer body, double radius) {
        KahluaTable list = LuaManager.platform.newTable();
        if (n == null || n.inView.isEmpty() || body.isDead() || body.getCurrentSquare() == null) return list;
        double cone = n.cone;       // of its last update
        double near = body.getDetectionRange();
        int count = 0;
        for (IsoZombie z : n.inView) {
            if (!isEnemy(z, body)) continue;
            double gap = Math.sqrt(distSq(z, body));
            boolean heard = z.getTarget() != null && gap < (runs(z) ? HEARD_RUNNING_TILES : HEARD_TILES);
            if (gap > radius || !heard && !inSight(body, z, cone, near)) continue;
            KahluaTable one = LuaManager.platform.newTable();
            one.rawset("z", z);
            one.rawset("gap", gap);
            one.rawset("me", z.getTarget() == body);
            one.rawset("speed", (double) (z.isCrawling() ? IsoZombie.SPEED_SHAMBLER : z.speedType));
            one.rawset("stands", Down.posture(z) == Down.STANDS);
            one.rawset("inside", housemate(z, body));
            one.rawset("thumps", z.getCurrentState() == ThumpState.instance());
            list.rawset((double) ++count, one);
        }
        return list;
    }

    private static boolean housemate(IsoZombie z, IsoPlayer body) {
        IsoBuilding house = body.getCurrentSquare().getBuilding();
        return house != null && z.getCurrentSquare() != null && z.getCurrentSquare().getBuilding() == house;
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

    /** So many on their feet are this close, whoever they are after. Not those behind a wall: it knows nothing of them. */
    static int standing(Npc n, IsoPlayer body, double radius) {
        int found = 0;
        if (n != null) for (IsoZombie z : n.inView) {
            if (distSq(z, body) <= radius * radius && !z.isDead() && isEnemy(z, body) && Math.abs(z.getZ() - body.getZ()) < 0.5f
                && Down.posture(z) == Down.STANDS) found++;
        }
        return found;
    }

    /** Steps are heard this near without seeing who it is, running ones from further away, blows on a door from afar. */
    private static final double STEPS_TILES = 5, STEPS_RUNNING_TILES = 10, BLOWS_TILES = 15;
    private static final double SIGHTS_TILES = 10;

    /**
     * The nearest zombie it hears and does not see, whoever that one is after: { x, y, gap, what, inside }, or null. One that
     * is in the same house, or on its way in through a window or a broken door, comes before all others: "inside".
     */
    static KahluaTable sound(Npc n, IsoPlayer body) {
        IsoCell cell = IsoWorld.instance.currentCell;
        if (cell == null || n == null || body.getCurrentSquare() == null) return null;
        IsoZombie best = null;
        double bestGap = BLOWS_TILES;
        boolean inside = false;
        double near = body.getDetectionRange();
        for (IsoZombie z : cell.getZombieList()) {
            double gap = Math.sqrt(distSq(z, body));
            if (gap >= BLOWS_TILES || !isEnemy(z, body)) continue;
            State state = z.getCurrentState();
            boolean blows = state == ThumpState.instance();
            boolean climbs = state == ClimbThroughWindowState.instance();
            boolean steps = climbs || state == PathFindState.instance() || state == WalkTowardState.instance() || state == LungeState.instance();
            boolean fast = z.speedType == IsoZombie.SPEED_SPRINTER && !z.isCrawling();
            if (!blows && (!steps || gap > (fast ? STEPS_RUNNING_TILES : STEPS_TILES))) continue;
            boolean in = !blows && housemate(z, body) || climbs && body.getCurrentSquare().getBuilding() != null;
            if (inside && !in || inside == in && gap >= bestGap) continue;
            if (n.inView.contains(z) && inSight(body, z, n.cone, near)) continue;
            best = z;
            bestGap = gap;
            inside = in;
        }
        if (best == null) return null;
        KahluaTable one = LuaManager.platform.newTable();
        one.rawset("x", (double) best.getX());
        one.rawset("y", (double) best.getY());
        one.rawset("gap", bestGap);
        State state = best.getCurrentState();
        one.rawset("what", state == ThumpState.instance() ? "blows on something" : state == ClimbThroughWindowState.instance() ? "somebody climbing in" : "steps");
        one.rawset("inside", inside);
        return one;
    }

    /** Somewhere else to look while it stands guard: any other direction, the open ones rather than a wall. { x, y } */
    static KahluaTable lookout(IsoPlayer body) {
        IsoCell cell = IsoWorld.instance.currentCell;
        IsoGridSquare here = body.getCurrentSquare();
        if (cell == null || here == null) return null;
        double facing = Math.atan2(body.getForwardDirectionY(), body.getForwardDirectionX());
        double[] free = new double[8];
        double all = 0;
        for (int i = 0; i < 8; i++) {
            double angle = i * Math.PI / 4;
            if (Math.cos(angle - facing) > 0.8) continue;       // looks there already
            int tiles = 0;
            while (tiles < SIGHTS_TILES) {
                IsoGridSquare s = cell.getGridSquare((int) Math.floor(body.getX() + Math.cos(angle) * (tiles + 1)),
                    (int) Math.floor(body.getY() + Math.sin(angle) * (tiles + 1)), here.getZ());
                if (s == null || !sees(cell, body, s)) break;
                tiles++;
            }
            all += free[i] = tiles * tiles;
        }
        if (all <= 0) return null;
        double pick = Rand.Next(10000) / 10000.0 * all;
        int chosen = 0;
        for (int i = 0; i < 8; i++) {
            if (free[i] <= 0) continue;
            chosen = i;
            pick -= free[i];
            if (pick < 0) break;
        }
        KahluaTable one = LuaManager.platform.newTable();
        one.rawset("x", body.getX() + Math.cos(chosen * Math.PI / 4) * 5);
        one.rawset("y", body.getY() + Math.sin(chosen * Math.PI / 4) * 5);
        return one;
    }

    /** It forgets again after the time the world's settings give zombies, unless it sees the body meanwhile. */
    static void sic(IsoZombie z, IsoPlayer body) {
        if (z.isDead() || body.isDead() || body.getCurrentSquare() == null || z.getCurrentSquare() == null) return;
        z.spottedLast = body;
        z.timeSinceSeenFlesh = 0;
        z.spotted(body, true);
    }

    /** A zombie beats on something right at this square. */
    static boolean beaten(IsoCell cell, IsoGridSquare door) {
        for (IsoZombie z : cell.getZombieList()) {
            if (z.getCurrentState() == ThumpState.instance() && (int) Math.floor(z.getZ()) == door.getZ()
                && Math.hypot(z.getX() - door.getX() - 0.5, z.getY() - door.getY() - 0.5) < 2) return true;
        }
        return false;
    }

    static boolean inhabited(IsoCell cell, IsoBuilding house) {
        for (IsoZombie z : cell.getZombieList()) if (z.getCurrentSquare() != null && z.getCurrentSquare().getBuilding() == house) return true;
        return false;
    }

    static boolean quiet(IsoCell cell, IsoGridSquare at, double radius) {
        for (IsoZombie z : cell.getZombieList()) {
            if (Math.hypot(z.getX() - at.getX() - 0.5, z.getY() - at.getY() - 0.5) < radius && !z.isDead()) return false;
        }
        return true;
    }

    static boolean clear(IsoCell cell, IsoGridSquare a, IsoGridSquare b) {
        LosUtil.TestResults r = LosUtil.lineClear(cell, a.getX(), a.getY(), a.getZ(), b.getX(), b.getY(), b.getZ(), false);
        return r != LosUtil.TestResults.Blocked && r != LosUtil.TestResults.ClearThroughClosedDoor;
    }

    /** Zombies it hears through walls and shut doors: those that beat on something within this many tiles, and any that is after somebody close by. */
    static int heard(IsoPlayer body, double radius) {
        IsoCell cell = IsoWorld.instance.currentCell;
        int found = 0;
        if (cell != null) for (IsoZombie z : cell.getZombieList()) {
            double d = distSq(z, body);
            if (d > radius * radius || !isEnemy(z, body)) continue;
            if (z.getCurrentState() == ThumpState.instance() || z.getTarget() != null && d < HEARD_TILES * HEARD_TILES) found++;
        }
        return found;
    }

    static boolean runs(IsoGameCharacter who) {
        return who instanceof IsoZombie z && z.speedType == IsoZombie.SPEED_SPRINTER && !z.isCrawling() && z.getTarget() != null;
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
        return sees(cell, from, (int) Math.floor(to.getX()), (int) Math.floor(to.getY()), (int) Math.floor(to.getZ()));
    }

    static boolean sees(IsoCell cell, IsoMovingObject from, IsoGridSquare to) {
        return sees(cell, from, to.getX(), to.getY(), to.getZ());
    }

    private static boolean sees(IsoCell cell, IsoMovingObject from, int x, int y, int z) {
        LosUtil.TestResults r = LosUtil.lineClear(cell,
            (int) Math.floor(from.getX()), (int) Math.floor(from.getY()), (int) Math.floor(from.getZ()), x, y, z, false);
        return r != LosUtil.TestResults.Blocked && r != LosUtil.TestResults.ClearThroughClosedDoor;
    }
}
