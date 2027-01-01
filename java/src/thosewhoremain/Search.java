package thosewhoremain;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.List;
import java.util.PriorityQueue;

/** The way to the nearest square wanted, room by room, through doors and over stairs. Knows nothing of the game: Survey tells it. */
final class Search {
    static final int WALL = 0, FREE = 1, DOOR = 2;
    /** A flight of stairs takes three squares, up to the north or to the west; NORTH + TOP is the last one before the next floor. */
    static final int NORTH = 0, WEST = 4, BOTTOM = 1, MIDDLE = 2, TOP = 3;
    /** A shut door, and another floor, are worth so many tiles more: first what is near, nothing unchecked left behind. */
    private static final double SHUT = 3, FLOOR = 8;

    interface Grid {
        boolean stands(int x, int y, int z);

        /** Between two squares side by side: WALL, FREE, or DOOR, a shut one. */
        int way(int x, int y, int z, int tx, int ty);

        /** 0, or NORTH or WEST + BOTTOM, MIDDLE, TOP. */
        int stairs(int x, int y, int z);

        boolean wanted(int x, int y, int z);

        /** What a step onto it costs, 1 as a rule. */
        double cost(int x, int y, int z);
    }

    /** near, far: the two sides of the first shut door on the way, or null. path: every square of it, the goal the last. */
    record Found(int[] goal, int[] near, int[] far, double cost, List<int[]> path) {}

    private record Node(int at, double cost) {}

    private final Grid grid;
    private final int x0, y0, z0, wide, high, deep;
    private double[] best;
    private int[] from;
    private PriorityQueue<Node> open;

    Search(Grid grid, int x0, int y0, int z0, int wide, int high, int deep) {
        this.grid = grid;
        this.x0 = x0;
        this.y0 = y0;
        this.z0 = z0;
        this.wide = wide;
        this.high = high;
        this.deep = deep;
    }

    /** The same bounds, other rules. */
    Search with(Grid other) {
        return new Search(other, x0, y0, z0, wide, high, deep);
    }

    int size() {
        return wide * high * deep;
    }

    /** The number of a square, or -1 outside the bounds. */
    int at(int x, int y, int z) {
        x -= x0;
        y -= y0;
        z -= z0;
        return x < 0 || y < 0 || z < 0 || x >= wide || y >= high || z >= deep ? -1 : (z * high + y) * wide + x;
    }

    int[] square(int at) {
        return new int[] { at % wide + x0, at / wide % high + y0, at / wide / high + z0 };
    }

    /** From there to the nearest one wanted, or null: none can be reached. */
    Found nearest(int x, int y, int z) {
        int start = at(x, y, z);
        if (start < 0) return null;
        best = new double[size()];
        from = new int[size()];
        Arrays.fill(best, Double.MAX_VALUE);
        open = new PriorityQueue<>((a, b) -> Double.compare(a.cost, b.cost));
        best[start] = 0;
        from[start] = -1;
        open.add(new Node(start, 0));
        while (!open.isEmpty()) {
            Node n = open.poll();
            if (n.cost > best[n.at]) continue;
            int[] s = square(n.at);
            if (grid.wanted(s[0], s[1], s[2])) return found(n);
            spread(n, s[0], s[1], s[2]);
        }
        return null;
    }

    private void spread(Node n, int x, int y, int z) {
        int here = grid.stairs(x, y, z);
        if (here != 0) {
            int ux = here > WEST ? -1 : 0, uy = here > WEST ? 0 : -1, part = here & 3;
            if (part == TOP) onto(n, x + ux, y + uy, z + 1, FLOOR);
            else if (grid.stairs(x + ux, y + uy, z) == here + 1) reach(n, x + ux, y + uy, z, 0);
            if (part == BOTTOM) {
                if (grid.way(x, y, z, x - ux, y - uy) != WALL) onto(n, x - ux, y - uy, z, 0);
            } else if (grid.stairs(x - ux, y - uy, z) == here - 1) reach(n, x - ux, y - uy, z, 0);
            return;
        }
        for (int i = 0; i < 4; i++) {
            int dx = i == 0 ? 1 : i == 1 ? -1 : 0, dy = i == 2 ? 1 : i == 3 ? -1 : 0;
            int there = grid.stairs(x + dx, y + dy, z);
            // Only at the foot, and straight on
            if (there != 0 ? there != (dy == -1 ? NORTH : dx == -1 ? WEST : -9) + BOTTOM : !grid.stands(x + dx, y + dy, z)) continue;
            int way = grid.way(x, y, z, x + dx, y + dy);
            if (way != WALL) reach(n, x + dx, y + dy, z, way == DOOR ? SHUT : 0);
        }
        if (grid.stairs(x, y + 1, z - 1) == NORTH + TOP) reach(n, x, y + 1, z - 1, FLOOR);
        if (grid.stairs(x + 1, y, z - 1) == WEST + TOP) reach(n, x + 1, y, z - 1, FLOOR);
    }

    private void onto(Node n, int x, int y, int z, double more) {
        if (grid.stairs(x, y, z) == 0 && grid.stands(x, y, z)) reach(n, x, y, z, more);
    }

    private void reach(Node n, int x, int y, int z, double more) {
        int to = at(x, y, z);
        if (to < 0) return;
        double cost = n.cost + grid.cost(x, y, z) + more;
        if (cost >= best[to]) return;
        best[to] = cost;
        from[to] = n.at;
        open.add(new Node(to, cost));
    }

    private Found found(Node n) {
        int[] near = null, far = null;
        List<int[]> path = new ArrayList<>();
        for (int at = n.at; from[at] >= 0; at = from[at]) {
            int[] b = square(at), a = square(from[at]);
            path.add(b);
            if (a[2] == b[2] && grid.way(a[0], a[1], a[2], b[0], b[1]) == DOOR) {       // the last one found is the first on the way
                near = a;
                far = b;
            }
        }
        Collections.reverse(path);
        return new Found(square(n.at), near, far, n.cost, path);
    }
}
