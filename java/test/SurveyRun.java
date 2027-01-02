package thosewhoremain;

import java.util.ArrayList;
import java.util.List;

/** The way through a house, on a map of letters: every room is seen, the near ones first, doors and stairs are found. */
public final class SurveyRun {
    private static int checks, failed;

    /** Letters are the floors of rooms, '.' is outside, '#' a wall, '+' a shut door and '/' an open one, each between two squares:
     *  squares stand at odd places, what is between them at even ones. 1 2 3: stairs up to the north, 4 5 6 to the west. */
    private static final class House implements Search.Grid {
        final String[][] floors;
        final boolean[][][] seen;
        final List<String> doors = new ArrayList<>(), locked = new ArrayList<>();
        final Search search;

        House(String[]... floors) {
            this.floors = floors;
            int wide = floors[0][0].length() / 2, high = floors[0].length / 2;
            seen = new boolean[floors.length][high][wide];
            search = new Search(this, 0, 0, 0, wide, high, floors.length);
        }

        private char at(int z, int row, int column) {
            return z < 0 || z >= floors.length || row < 0 || row >= floors[z].length || column < 0 || column >= floors[z][row].length() ? '#' : floors[z][row].charAt(column);
        }

        char room(int x, int y, int z) {
            return at(z, 2 * y + 1, 2 * x + 1);
        }

        @Override public boolean stands(int x, int y, int z) {
            char c = room(x, y, z);
            return c != '#' && c != ' ';
        }

        @Override public int way(int x, int y, int z, int tx, int ty) {
            char c = at(z, y + ty + 1, x + tx + 1);
            return c == '#' || c == '+' && locked.contains(name(x, y, z, tx, ty)) ? Search.WALL : c == '+' ? Search.DOOR : Search.FREE;
        }

        static String name(int x, int y, int z, int tx, int ty) {
            return (x + tx) + "," + (y + ty) + "," + z;
        }

        @Override public int stairs(int x, int y, int z) {
            char c = room(x, y, z);
            return c >= '1' && c <= '3' ? Search.NORTH + c - '0' : c >= '4' && c <= '6' ? Search.WEST + c - '3' : 0;
        }

        @Override public boolean wanted(int x, int y, int z) {
            return !seen[z][y][x] && Character.isLetter(room(x, y, z));
        }

        @Override public double cost(int x, int y, int z) {
            return room(x, y, z) == '.' ? 3 : 1;
        }

        /** Goes through it; a room is seen once one stands in it. The rooms in the order they were entered. */
        String walk(int x, int y, int z) {
            StringBuilder order = new StringBuilder();
            for (int i = 0; i < 200; i++) {
                Search.Found f = search.nearest(x, y, z);
                if (f == null) return order.toString();
                if (f.near() != null) {
                    String name = name(f.near()[0], f.near()[1], f.near()[2], f.far()[0], f.far()[1]);
                    doors.add(name);
                    if (f.cost() > 500) return "endless";
                    opened(f);
                    x = f.near()[0]; y = f.near()[1]; z = f.near()[2];
                    continue;
                }
                x = f.goal()[0]; y = f.goal()[1]; z = f.goal()[2];
                char c = room(x, y, z);
                order.append(c);
                for (int b = 0; b < seen[z].length; b++) for (int a = 0; a < seen[z][b].length; a++) if (room(a, b, z) == c) seen[z][b][a] = true;
            }
            return "no end";
        }

        private void opened(Search.Found f) {
            int z = f.near()[2], row = f.near()[1] + f.far()[1] + 1, column = f.near()[0] + f.far()[0] + 1;
            StringBuilder line = new StringBuilder(floors[z][row]);
            line.setCharAt(column, '/');
            floors[z][row] = line.toString();
        }
    }

    private static void check(boolean ok, String what) {
        checks++;
        if (ok) return;
        failed++;
        System.out.println("  FAILED " + what);
    }

    private static String[] ground() {
        return new String[] {
            "###############",
            "#a a#b b b#c c#",
            "#   #     #   #",
            "#a a/b b b+c c#",
            "#   #     #   #",
            "#a a#b b b#c c#",
            "###+#######+###",
            "#h h h h h h h#",
            "#             #",
            "#h h h h h h h#",
            "#####+#########",
            "#. . . . . . .#",
            "#. . . . . . .#",
            "#. . . . . . .#",
            "###############",
        };
    }

    public static void main(String[] args) {
        House house = new House(ground());
        String order = house.walk(0, 6, 0);
        check(order.length() == 4 && order.startsWith("h") && order.contains("a") && order.contains("b") && order.contains("c"), "all rooms, the hall first: " + order);
        check(order.contains("ab") || order.contains("ba"), "what is open and near before what is behind a door: " + order);
        check(house.doors.size() >= 3 && house.doors.get(0).equals("4,9,0"), "the front door first: " + house.doors);

        house = new House(ground());
        house.locked.add("4,9,0");
        check(house.walk(0, 6, 0).isEmpty(), "the front door is locked: no way in");

        house = new House(ground());
        house.locked.add("2,5,0");
        order = house.walk(0, 6, 0);
        check(order.equals("hcba"), "one door is locked: round by the others, " + order);

        // Upstairs, by stairs to the north and by stairs to the west
        String[] low = {
            "###########",
            "#a a a a a#",
            "#         #",
            "#a 3 a a a#",
            "#         #",
            "#a 2 a a a#",
            "#         #",
            "#a 1 a a a#",
            "#         #",
            "#a a a a a#",
            "###########",
        }, high = {
            "###########",
            "#u u u#v v#",
            "#     #   #",
            "#u   u+v v#",
            "#     #   #",
            "#u   u#v v#",
            "#     #   #",
            "#u   u#v v#",
            "#     #   #",
            "#u u u#v v#",
            "###########",
        };
        house = new House(low.clone(), high.clone());
        check(house.walk(4, 4, 0).equals("auv"), "up the stairs");
        house = new House(low.clone(), high.clone());
        check(house.walk(4, 4, 1).equals("vua"), "from above and down again");
        Search.Found f = new House(low.clone(), high.clone()).search.nearest(0, 2, 0);
        check(f != null && f.goal()[2] == 0, "this floor first");
        String[] west = { "###########", "#a 6 5 4 a#", "#         #", "#a a a a a#", "###########" }, over = { "###########", "#u       u#", "#         #", "#u u u u u#", "###########" };
        house = new House(west, over);
        check(house.walk(0, 1, 0).equals("au"), "stairs to the west");
        // A cellar with its stairs under a hut in the garden: out by the one door, in by the other, and down
        String[] cellar = { "###########", "#        ##", "#        ##", "#s s s s 3#", "#         #", "#s s s s 2#", "#         #", "#s s s s 1#", "#         #", "#s s s s s#", "###########" };
        String[] garden = { "###########", "#a a#. .+h#", "#   #   ###", "#a a#. .# #", "#   #   # #", "#a a+. .# #", "#   #   # #", "#a a#. .# #", "#   #   ###", "#a a#. . .#", "###########" };
        house = new House(cellar, garden);
        order = house.walk(0, 0, 1);
        check(order.equals("ahs"), "into the hut and down: " + order + " " + house.doors);
        // From the side nobody gets onto them
        house = new House(new String[] { "#######", "#a a a#", "#     #", "###3###", "#     #", "#  2  #", "#     #", "###1###", "#######", "#######" },
            new String[] { "#######", "#u u u#", "#     #", "#     #", "#     #", "#     #", "#     #", "#     #", "#######", "#######" });
        check(house.walk(0, 0, 0).equals("a"), "not from behind onto the stairs");
        f = new House(ground()).search.nearest(0, 6, 0);
        check(!f.path().isEmpty() && java.util.Arrays.equals(f.path().getLast(), f.goal()), "the path ends at the goal");
        int[] before = { 0, 6, 0 };
        boolean whole = true;
        for (int[] s : f.path()) {
            whole &= Math.abs(s[0] - before[0]) + Math.abs(s[1] - before[1]) == 1;
            before = s;
        }
        check(whole, "step by step");
        check(new House(ground()).search.nearest(-5, 3, 0) == null, "from outside the bounds: nothing, and no error");
        System.out.println((failed == 0 ? "survey: all " : "survey: FAILED " + failed + " of ") + checks + " checks");
        if (failed > 0) System.exit(1);
    }
}
