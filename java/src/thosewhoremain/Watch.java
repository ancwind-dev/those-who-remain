package thosewhoremain;

import java.util.ArrayDeque;
import java.util.IdentityHashMap;
import java.util.Iterator;
import java.util.Locale;
import java.util.Map;
import java.util.TreeMap;
import zombie.characters.IsoPlayer;
import zombie.characters.IsoZombie;
import zombie.iso.IsoCell;
import zombie.iso.IsoMovingObject;
import zombie.iso.IsoWorld;

/**
 * The zombies' own log, with -debug only: what those near the player or an NPC do, and which of them our mod has had a
 * hand in. When zombies behave oddly it tells whether that is ours or the game's. It only looks, it changes nothing.
 */
final class Watch {
    private static final double TILES = 30;
    /** So many at once; the summary says how many more there were. */
    private static final int MOST = 80;
    private static final int MAX_LINES = 2000;
    private static final long SUMMARY_MS = 30_000;
    /** Wants somebody and has not moved for so long. */
    private static final long STUCK_MS = 10_000;

    private static final class Seen {
        final Changes changes = new Changes();
        /** "-" never touched, "s" our code let it look at an NPC, "n" an NPC has been its target. */
        String hand = "-";
        double x;
        double y;
        long still;
        boolean told;
        long round;
    }

    private static final Map<IsoZombie, Seen> SEEN = new IdentityHashMap<>();
    private static final ArrayDeque<String> LINES = new ArrayDeque<>();
    private static long round;
    private static long nextSummary;
    private static boolean on;

    private Watch() {}

    static void reset() {
        SEEN.clear();
        LINES.clear();
        nextSummary = 0;
        on = false;
    }

    static String take() {
        return LINES.pollFirst();
    }

    /** Our code gave this zombie the chance to notice an NPC. */
    static void shown(IsoZombie z) {
        if (!on) return;
        Seen s = SEEN.get(z);
        if (s != null && s.hand.equals("-")) s.hand = "s";
    }

    /** A few times a second. */
    static void look() {
        IsoCell cell = IsoWorld.instance.currentCell;
        IsoPlayer player = IsoPlayer.players[0];
        if (cell == null || player == null) return;
        on = true;
        round++;
        long now = System.currentTimeMillis();
        int near = 0, left = 0, player0 = 0, npcs = 0, nobody = 0, touched = 0;
        Map<String, Integer> states = new TreeMap<>();
        for (IsoZombie z : cell.getZombieList()) {
            if (z.isDead() || !close(z, player)) continue;
            near++;
            Seen s = SEEN.get(z);
            if (s == null) {
                if (SEEN.size() >= MOST) {
                    left++;
                    continue;
                }
                SEEN.put(z, s = new Seen());
                s.still = now;
            }
            s.round = round;
            IsoMovingObject t = z.getTarget();
            if (t == null) nobody++;
            else if (t == player) player0++;
            else if (t instanceof IsoPlayer p && Bodies.isBody(p)) {
                npcs++;
                s.hand = "n";
            }
            if (!s.hand.equals("-")) touched++;
            String state = z.getCurrentActionContextStateName();
            states.merge(state, 1, Integer::sum);
            for (String line : s.changes.see(state + ", wants " + who(t, player) + (z.isUseless() ? ", useless" : ""), now)) say(z, s, line);
            stuck(z, s, t, state, now);
        }
        for (Iterator<Map.Entry<IsoZombie, Seen>> it = SEEN.entrySet().iterator(); it.hasNext(); ) {
            Map.Entry<IsoZombie, Seen> e = it.next();
            if (e.getValue().round == round) continue;
            for (String line : e.getValue().changes.rest()) say(e.getKey(), e.getValue(), line);
            say(e.getKey(), e.getValue(), e.getKey().isDead() ? "dead" : "out of sight");
            it.remove();
        }
        if (now < nextSummary) return;
        nextSummary = now + SUMMARY_MS;
        int strays = Sight.strays();
        add(String.format(Locale.ROOT,
            "ALL      | %d loaded, %d near%s; want the player %d, an NPC %d, nobody %d; touched by us %d; after a removed NPC %d%s; %s",
            cell.getZombieList().size(), near, left == 0 ? "" : " (" + left + " too many to follow)", player0, npcs, nobody, touched, strays,
            strays == 0 ? "" : " PROBLEM", states));
        if (strays > 0) Log.warn(strays + " zombies still want a removed NPC");
    }

    private static void stuck(IsoZombie z, Seen s, IsoMovingObject target, String state, long now) {
        boolean busy = state.contains("attack") || state.contains("thump") || state.contains("eat") || state.contains("ground")
            || state.contains("climb") || state.contains("getup");
        if (target == null || busy || Math.hypot(z.getX() - s.x, z.getY() - s.y) > 0.3) {
            s.x = z.getX();
            s.y = z.getY();
            s.still = now;
            s.told = false;
        } else if (!s.told && now - s.still > STUCK_MS) {
            s.told = true;
            say(z, s, "STUCK wants somebody and has not moved for " + STUCK_MS / 1000 + " s, " + state);
        }
    }

    private static boolean close(IsoZombie z, IsoPlayer player) {
        if (Math.hypot(z.getX() - player.getX(), z.getY() - player.getY()) < TILES) return true;
        for (IsoPlayer b : Bodies.bodies()) if (Math.hypot(z.getX() - b.getX(), z.getY() - b.getY()) < TILES) return true;
        return false;
    }

    private static String who(IsoMovingObject t, IsoPlayer player) {
        if (t == null) return "nobody";
        if (t == player) return "the player";
        if (t instanceof IsoPlayer p && p.getDescriptor() != null) {
            return (Bodies.isBody(p) ? "NPC " : "a removed NPC ") + p.getDescriptor().getForename() + " " + p.getDescriptor().getSurname();
        }
        return t.getClass().getSimpleName();
    }

    private static void say(IsoZombie z, Seen s, String line) {
        add(String.format(Locale.ROOT, "%-6s %s | %.0f,%.0f,%.0f: %s", Sight.id(z), s.hand, z.getX(), z.getY(), z.getZ(), line));
    }

    private static void add(String line) {
        if (LINES.size() >= MAX_LINES) LINES.removeFirst();
        LINES.addLast(line);
    }
}
