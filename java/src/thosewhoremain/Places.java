package thosewhoremain;

import java.util.ArrayList;
import java.util.List;
import se.krka.kahlua.vm.KahluaTable;
import zombie.Lua.LuaManager;
import zombie.characters.IsoPlayer;
import zombie.iso.IsoCell;
import zombie.iso.IsoGridSquare;
import zombie.iso.IsoWorld;

/** Where a body goes that wants to follow somebody unseen, to hide from them, or to get away from them. For Will.lua. */
final class Places {
    private static final int ANGLES = 24, BEST = 6;
    /** When it gets away: no more than two of them the same way, in case there is no getting through there. */
    private static final double SAME_WAY = 0.7;
    private static final int SAME_WAY_MOST = 2;
    /** So many tiles from the one it follows, and from itself for the other two. */
    private static final int[] FOLLOW = {8, 10, 12, 14}, HIDE = {3, 5, 7, 9, 12, 15}, LEAVE = {12, 17, 22};
    /** On the way there never nearer to them than this, unless it is so near already. */
    private static final double PASSES = 5;
    /** In front of them and in the open; behind something low; out of their sight; somewhere they would have to come in. */
    private static final double BEFORE_THEM = 8, LOW_COVER = 4, UNSEEN = 7, INDOORS = 3;
    private static final double NEAR_THEM = 20;

    private record Place(IsoGridSquare square, double score, boolean unseen) {}

    private Places() {}

    /** Of { x, y, z, unseen: there is something solid between there and them }, no two close together. */
    static KahluaTable find(IsoPlayer body, String kind, double x, double y, double z, double fx, double fy) {
        KahluaTable list = LuaManager.platform.newTable();
        IsoCell cell = IsoWorld.instance.currentCell;
        IsoGridSquare here = body.getCurrentSquare();
        if (cell == null || here == null) return list;
        IsoGridSquare them = cell.getGridSquare((int) Math.floor(x), (int) Math.floor(y), (int) Math.floor(z));
        if (them == null) return list;
        boolean follow = kind.equals("follow"), hide = kind.equals("hide");
        double bx = body.getX(), by = body.getY(), now = Math.hypot(bx - x, by - y);
        List<Place> found = new ArrayList<>();
        for (int tiles : follow ? FOLLOW : hide ? HIDE : LEAVE) {
            for (int i = 0; i < ANGLES; i++) {
                double angle = i * 2 * Math.PI / ANGLES;
                IsoGridSquare s = cell.getGridSquare((int) Math.floor((follow ? x : bx) + Math.cos(angle) * tiles),
                    (int) Math.floor((follow ? y : by) + Math.sin(angle) * tiles), here.getZ());
                if (s == null || !s.isFree(false)) continue;
                double sx = s.getX() + 0.5 - x, sy = s.getY() + 0.5 - y, gap = Math.hypot(sx, sy);
                double way = Math.hypot(s.getX() + 0.5 - bx, s.getY() + 0.5 - by);
                double score = s.getRoom() == here.getRoom() ? 0 : -INDOORS;
                if (passes(bx, by, s.getX() + 0.5, s.getY() + 0.5, x, y) < Math.min(PASSES, now - 1)) score -= NEAR_THEM;
                boolean unseen = !Sight.clear(cell, them, s);
                if (follow) {
                    // It wants to go on seeing them
                    if (unseen) continue;
                    score -= way * 0.4;
                    boolean covered = Senses.behindSomething(them, s);
                    if (covered) score += LOW_COVER;
                    else if (gap > 0 && (sx * fx + sy * fy) / gap > 0.2) score -= BEFORE_THEM;
                } else if (hide) {
                    if (!unseen || gap < PASSES) continue;
                    score += Math.min(gap, 14) * 0.4 - way;
                } else {
                    if (gap < now) continue;
                    score += gap + (unseen ? UNSEEN : 0) - way * 0.3;
                }
                found.add(new Place(s, score, unseen));
            }
        }
        found.sort((a, b) -> Double.compare(b.score, a.score));
        List<Place> best = new ArrayList<>();
        for (Place p : found) {
            if (best.size() >= BEST) break;
            boolean apart = true;
            for (Place other : best) apart &= Math.abs(other.square.getX() - p.square.getX()) + Math.abs(other.square.getY() - p.square.getY()) > 2;
            if (!apart || kind.equals("leave") && sameWay(best, p, bx, by) >= SAME_WAY_MOST) continue;
            best.add(p);
            KahluaTable one = LuaManager.platform.newTable();
            one.rawset("x", (double) p.square.getX());
            one.rawset("y", (double) p.square.getY());
            one.rawset("z", (double) p.square.getZ());
            one.rawset("unseen", p.unseen);
            list.rawset((double) best.size(), one);
        }
        return list;
    }

    private static int sameWay(List<Place> best, Place p, double bx, double by) {
        double px = p.square.getX() + 0.5 - bx, py = p.square.getY() + 0.5 - by, far = Math.hypot(px, py);
        int n = 0;
        for (Place other : best) {
            double ox = other.square.getX() + 0.5 - bx, oy = other.square.getY() + 0.5 - by;
            if (px * ox + py * oy > SAME_WAY * far * Math.hypot(ox, oy)) n++;
        }
        return n;
    }

    /** How near to them the straight way comes. */
    private static double passes(double ax, double ay, double bx, double by, double x, double y) {
        double dx = bx - ax, dy = by - ay;
        double along = Math.max(0, Math.min(1, ((x - ax) * dx + (y - ay) * dy) / Math.max(0.01, dx * dx + dy * dy)));
        return Math.hypot(ax + dx * along - x, ay + dy * along - y);
    }
}
