package thosewhoremain;

import java.util.ArrayList;
import java.util.Collections;
import java.util.IdentityHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Set;
import se.krka.kahlua.vm.KahluaTable;
import zombie.Lua.LuaManager;
import zombie.characters.IsoPlayer;
import zombie.core.random.Rand;
import zombie.core.textures.ColorInfo;
import zombie.inventory.ItemContainer;
import zombie.iso.BuildingDef;
import zombie.iso.IsoCell;
import zombie.iso.IsoGridSquare;
import zombie.iso.IsoObject;
import zombie.iso.IsoWorld;
import zombie.iso.SpriteDetails.IsoObjectType;
import zombie.iso.areas.IsoBuilding;
import zombie.iso.areas.IsoRoom;
import zombie.iso.objects.IsoDoor;
import zombie.iso.objects.IsoThumpable;
import zombie.iso.objects.IsoWorldInventoryObject;
import zombie.iso.weather.ClimateManager;

/**
 * Which squares of a house one body has looked at, and where to go next: for Clear.lua. A square is seen when it lies before
 * its eyes, nothing is in between and there is light enough: in the dark that is a few steps. That a house has more rooms
 * than it sees it knows as anybody does who stands before one; what is in them it does not.
 */
final class Survey implements Search.Grid {
    private static final int MOST_ROOMS = 40, MOST_SQUARES = 1500;
    /** Around the house: to a shed or another wing it goes through the garden. */
    private static final int AROUND = 6;
    private static final int STRETCH = 4;
    private static final double OUTSIDE = 3;
    private static final double DARK_TILES = 2.5, LIGHT_TILES = 12, FELT_TILES = 1.5;
    /** Half of the day's light comes in by the windows: as little as that is enough to see by. */
    static final double INDOORS = 0.5;
    private static final double ENOUGH = 0.6;
    /** One place it does not get to stands for those next to it. */
    private static final double SKIP_TILES = 3;
    private static final byte UNSEEN = 1, SEEN = 2, SKIPPED = 3;

    private static final class Room {
        String name;
        int left, all, skipped;
        boolean told;
    }

    final IsoBuilding building;
    /** All its rooms, with those under the ground. */
    private final List<IsoRoom> all;
    private final List<Room> rooms = new ArrayList<>();
    private Search search;
    private byte[] state;
    private Room[] roomOf;
    private int goal = -1;
    /** Doors that stayed shut. */
    private final Set<IsoObject> shut = Collections.newSetFromMap(new IdentityHashMap<>());

    private Survey(IsoBuilding building, List<IsoRoom> all) {
        this.building = building;
        this.all = all;
    }

    /**
     * The basements of a house. To the game what lies below the ground is a building of its own, even with the stairs in the middle of
     * the house (Basements.getBuildingToMergeWith); the small hut over stairs in the garden belongs to the house as a rule. So: where
     * stairs come up into this one, there its basement is.
     */
    static Set<IsoBuilding> cellars(IsoBuilding building) {
        Set<IsoBuilding> found = new LinkedHashSet<>();
        BuildingDef def = building.getDef();
        if (def == null) return found;
        int z = def.getMinLevel() - 1;
        for (int x = def.getX() - 1; x <= def.getX2() + 1; x++) {
            for (int y = def.getY() - 1; y <= def.getY2() + 1; y++) {
                IsoGridSquare s = get(x, y, z);
                int part = stairsAt(s);
                if (part != Search.NORTH + Search.TOP && part != Search.WEST + Search.TOP) continue;
                IsoGridSquare up = part > Search.WEST ? get(x - 1, y, z + 1) : get(x, y - 1, z + 1);
                if (up == null || up.getBuilding() != building || s.getBuilding() == null || s.getBuilding() == building) continue;
                found.add(s.getBuilding());
            }
        }
        return found;
    }

    /** Squares one can stand on in these rooms; counts the rooms that have any. */
    private static int gather(List<IsoRoom> from, List<IsoRoom> rooms, List<IsoGridSquare> squares) {
        int count = 0;
        for (IsoRoom room : from) {
            if (room.getRoomDef() != null && room.getRoomDef().isEmptyOutside()) continue;
            rooms.add(room);
            int before = squares.size();
            for (IsoGridSquare s : room.squares) if (s != null && s.isFree(false)) squares.add(s);
            if (squares.size() > before) count++;
        }
        return count;
    }

    /** { rooms, squares, big: too much for one, near: the nearest square of it on this floor,
     *  below: rooms under the ground, cellars: building -> true }. Goes on with the one it has of this house already, unless again. */
    static KahluaTable begin(Npc n, IsoPlayer body, IsoBuilding building, boolean again) {
        KahluaTable one = LuaManager.platform.newTable();
        List<IsoGridSquare> squares = new ArrayList<>();
        List<IsoRoom> all = new ArrayList<>();
        int rooms = gather(building.rooms, all, squares), below = 0;
        KahluaTable cellars = LuaManager.platform.newTable();
        for (IsoBuilding cellar : cellars(building)) {
            List<IsoGridSquare> more = new ArrayList<>();
            List<IsoRoom> under = new ArrayList<>();
            int count = gather(cellar.rooms, under, more);
            // A whole bunker under a small house: that is not for one, but the house is
            if (rooms + count > MOST_ROOMS || squares.size() + more.size() > MOST_SQUARES) continue;
            squares.addAll(more);
            all.addAll(under);
            rooms += count;
            below += count;
            cellars.rawset(cellar, true);
        }
        one.rawset("below", (double) below);
        one.rawset("cellars", cellars);
        boolean big = rooms > MOST_ROOMS || squares.size() > MOST_SQUARES;
        one.rawset("rooms", (double) rooms);
        one.rawset("squares", (double) squares.size());
        one.rawset("big", big);
        IsoGridSquare near = null;
        for (IsoGridSquare s : squares) if (s.getZ() == (int) Math.floor(body.getZ()) && (near == null || gap(s, body) < gap(near, body))) near = s;
        if (near != null) one.rawset("near", near);
        if (big || rooms == 0) return one;
        if (again || n.survey == null || n.survey.building != building) {
            n.survey = new Survey(building, all);
            n.survey.fill(squares);
        }
        return one;
    }

    private static double gap(IsoGridSquare s, IsoPlayer body) {
        return Math.hypot(s.getX() + 0.5 - body.getX(), s.getY() + 0.5 - body.getY());
    }

    private void fill(List<IsoGridSquare> squares) {
        int[] low = { Integer.MAX_VALUE, Integer.MAX_VALUE, Integer.MAX_VALUE }, high = { Integer.MIN_VALUE, Integer.MIN_VALUE, Integer.MIN_VALUE };
        for (IsoGridSquare s : squares) {
            int[] at = { s.getX(), s.getY(), s.getZ() };
            for (int i = 0; i < 3; i++) {
                low[i] = Math.min(low[i], at[i]);
                high[i] = Math.max(high[i], at[i]);
            }
        }
        search = new Search(this, low[0] - AROUND, low[1] - AROUND, low[2],
            high[0] - low[0] + 1 + 2 * AROUND, high[1] - low[1] + 1 + 2 * AROUND, high[2] - low[2] + 1);
        state = new byte[search.size()];
        roomOf = new Room[search.size()];
        IdentityHashMap<IsoRoom, Room> known = new IdentityHashMap<>();
        for (IsoGridSquare s : squares) {
            int at = search.at(s.getX(), s.getY(), s.getZ());
            if (state[at] != 0) continue;
            Room room = known.computeIfAbsent(s.getRoom(), r -> {
                Room made = new Room();
                made.name = r == null || r.getName() == null ? "room" : r.getName();
                rooms.add(made);
                return made;
            });
            state[at] = UNSEEN;
            roomOf[at] = room;
            room.left++;
            room.all++;
        }
    }

    // ----- the house, for Search -----

    private static IsoGridSquare get(int x, int y, int z) {
        IsoCell cell = IsoWorld.instance.currentCell;
        return cell == null ? null : cell.getGridSquare(x, y, z);
    }

    @Override
    public boolean stands(int x, int y, int z) {
        IsoGridSquare s = get(x, y, z);
        return s != null && s.isFree(false);
    }

    @Override
    public int way(int x, int y, int z, int tx, int ty) {
        return between(get(x, y, z), get(tx, ty, z), shut);
    }

    /** Between two squares side by side, the doors in this set taken for walls. */
    static int between(IsoGridSquare a, IsoGridSquare b, Set<IsoObject> shut) {
        if (a == null || b == null || a.isWallTo(b) || a.isWindowTo(b) || a.getWindowTo(b) != null || a.isHoppableTo(b)) return Search.WALL;
        if (!a.isDoorBlockedTo(b)) return a.isBlockedTo(b) ? Search.WALL : Search.FREE;
        IsoObject door = a.getDoorTo(b);
        return door == null || shut.contains(door) || !opens(door) ? Search.WALL : Search.DOOR;
    }

    private static boolean opens(IsoObject door) {
        if (door instanceof IsoDoor d) return !d.isBarricaded() && !d.isObstructed() && !d.isDestroyed();
        return door instanceof IsoThumpable t && !t.isBarricaded() && !t.isDestroyed();
    }

    private static final IsoObjectType[] STAIRS = { IsoObjectType.stairsBN, IsoObjectType.stairsMN, IsoObjectType.stairsTN,
        IsoObjectType.stairsBW, IsoObjectType.stairsMW, IsoObjectType.stairsTW };

    @Override
    public int stairs(int x, int y, int z) {
        return stairsAt(get(x, y, z));
    }

    private static int stairsAt(IsoGridSquare s) {
        if (s == null || !s.HasStairs()) return 0;
        for (int i = 0; i < 6; i++) if (s.has(STAIRS[i])) return (i < 3 ? Search.NORTH : Search.WEST) + i % 3 + 1;
        return 0;
    }

    @Override
    public boolean wanted(int x, int y, int z) {
        return state[search.at(x, y, z)] == UNSEEN;
    }

    @Override
    public double cost(int x, int y, int z) {
        return state[search.at(x, y, z)] == 0 ? OUTSIDE : 1;
    }

    /** The garden without the house: low fences and gates count as open, the doors of the house do not. */
    private final class Garden implements Search.Grid {
        private final IsoGridSquare to;

        Garden(IsoGridSquare to) {
            this.to = to;
        }

        @Override public boolean stands(int x, int y, int z) {
            int at = search.at(x, y, z);
            return at >= 0 && state[at] == 0 && Survey.this.stands(x, y, z);
        }

        @Override public int way(int x, int y, int z, int tx, int ty) {
            if (Survey.this.way(x, y, z, tx, ty) != Search.WALL) return Search.FREE;
            IsoGridSquare a = get(x, y, z), b = get(tx, ty, z);
            return a != null && b != null && a.isHoppableTo(b) && !a.isWallTo(b) ? Search.FREE : Search.WALL;
        }

        @Override public int stairs(int x, int y, int z) {
            return 0;
        }

        @Override public boolean wanted(int x, int y, int z) {
            return x == to.getX() && y == to.getY() && z == to.getZ();
        }

        @Override public double cost(int x, int y, int z) {
            return 1;
        }
    }

    /**
     * The way round the house to another door, in short stretches: a list of squares, or nil. The game takes a locked door for
     * a way and leads straight through the house (seen in 0.9.0: no step towards the other two doors).
     */
    KahluaTable around(IsoPlayer body, IsoGridSquare to) {
        IsoGridSquare here = body.getCurrentSquare();
        if (here == null) return null;
        Search.Found f = search.with(new Garden(to)).nearest(here.getX(), here.getY(), here.getZ());
        if (f == null) return null;
        KahluaTable list = LuaManager.platform.newTable();
        int count = 0, last = f.path().size() - 1;
        for (int i = 0; i <= last; i++) {
            if (i != last && (i % STRETCH != STRETCH - 1 || last - i < 2)) continue;
            int[] s = f.path().get(i);
            list.rawset((double) ++count, get(s[0], s[1], s[2]));
        }
        return list;
    }

    /** This house as it knows it, and one square in it that it wants to get to. */
    private record Only(Survey house, int x, int y, int z) implements Search.Grid {
        @Override public boolean stands(int a, int b, int c) {
            return house.stands(a, b, c);
        }

        @Override public int way(int a, int b, int c, int tx, int ty) {
            return house.way(a, b, c, tx, ty);
        }

        @Override public int stairs(int a, int b, int c) {
            return house.stairs(a, b, c);
        }

        @Override public boolean wanted(int a, int b, int c) {
            return a == x && b == y && c == z;
        }

        @Override public double cost(int a, int b, int c) {
            return house.cost(a, b, c);
        }
    }

    private static final int LONGEST = 40;

    /** The middles of the squares from here to there, on one floor and through nothing shut; null: there is no such way. */
    List<float[]> way(IsoGridSquare here, int x, int y, int z) {
        if (search.at(x, y, z) < 0) return null;
        Search.Found f = search.with(new Only(this, x, y, z)).nearest(here.getX(), here.getY(), here.getZ());
        if (f == null || f.near() != null || f.path().size() > LONGEST || here.HasStairs()) return null;
        List<float[]> way = new ArrayList<>();
        for (int[] s : f.path()) {
            if (s[2] != z || stairs(s[0], s[1], s[2]) != 0) return null;
            way.add(new float[] { s[0] + 0.5f, s[1] + 0.5f });
        }
        if (way.isEmpty()) way.add(new float[] { x + 0.5f, y + 0.5f });
        return way;
    }

    // ----- what things are kept in -----

    /**
     * Cupboards, shelves, fridges in the part of the house it has seen; every: in all of it, for the scene. What is in them nobody
     * knows before they are opened. { box, type, room, x, y, z, stand: the square to reach it from }
     */
    KahluaTable stores(IsoPlayer body, boolean every) {
        KahluaTable list = LuaManager.platform.newTable();
        int count = 0;
        for (IsoRoom room : all) {
            for (IsoGridSquare s : room.squares) {
                if (s == null) continue;
                IsoGridSquare stand = null;
                for (int i = 0; i < s.getObjects().size(); i++) {
                    IsoObject o = s.getObjects().get(i);
                    for (int k = 0; k < o.getContainerCount(); k++) {
                        ItemContainer box = o.getContainerByIndex(k);
                        if (box == null || box.getType() == null) continue;
                        if (stand == null) stand = beside(s, body, every);
                        if (stand == null) continue;
                        KahluaTable one = LuaManager.platform.newTable();
                        one.rawset("box", box);
                        one.rawset("object", o);
                        one.rawset("type", box.getType());
                        one.rawset("room", room.getName() == null ? "room" : room.getName());
                        one.rawset("x", s.getX() + 0.5);
                        one.rawset("y", s.getY() + 0.5);
                        one.rawset("z", (double) s.getZ());
                        one.rawset("stand", stand);
                        list.rawset((double) ++count, one);
                    }
                }
            }
        }
        return list;
    }

    /** What lies about in the part it has seen, on the floor or on a table: { item, room, x, y, z, stand }. */
    KahluaTable lying(IsoPlayer body) {
        KahluaTable list = LuaManager.platform.newTable();
        int count = 0;
        for (IsoRoom room : all) {
            for (IsoGridSquare s : room.squares) {
                if (s == null || s.getWorldObjects().isEmpty()) continue;
                IsoGridSquare stand = beside(s, body, false);
                if (stand == null) continue;
                for (IsoWorldInventoryObject o : s.getWorldObjects()) {
                    if (o.getItem() == null) continue;
                    KahluaTable one = LuaManager.platform.newTable();
                    one.rawset("item", o.getItem());
                    one.rawset("room", room.getName() == null ? "room" : room.getName());
                    one.rawset("x", s.getX() + 0.5);
                    one.rawset("y", s.getY() + 0.5);
                    one.rawset("z", (double) s.getZ());
                    one.rawset("stand", stand);
                    list.rawset((double) ++count, one);
                }
            }
        }
        return list;
    }

    /** Where to stand to reach what is on this square: on it, or next to it with no wall in between; the nearest to the body. */
    private IsoGridSquare beside(IsoGridSquare s, IsoPlayer body, boolean every) {
        IsoGridSquare best = null;
        for (int i = 0; i < 5; i++) {
            int x = s.getX() + (i == 1 ? 1 : i == 2 ? -1 : 0), y = s.getY() + (i == 3 ? 1 : i == 4 ? -1 : 0), at = search.at(x, y, s.getZ());
            if (at < 0 || state[at] == 0 || !every && state[at] != SEEN || stairs(x, y, s.getZ()) != 0) continue;
            IsoGridSquare a = get(x, y, s.getZ());
            if (a == null || !a.isFree(false)) continue;
            if (!touches(a, s)) continue;
            if (best == null || gap(a, body) < gap(best, body)) best = a;
        }
        return best;
    }

    /** From here the hands get there: no wall, window or door in between. */
    static boolean touches(IsoGridSquare a, IsoGridSquare s) {
        return a == s || !a.isWallTo(s) && !a.isWindowTo(s) && a.getWindowTo(s) == null && a.getDoorTo(s) == null;
    }

    // ----- looking -----

    /** How far it makes out what is on this square. */
    static double reach(IsoGridSquare s, double day) {
        ColorInfo info = s.getLightInfo(0);
        double light = Math.max(day * INDOORS, info == null ? 0 : Math.max(info.r, Math.max(info.g, info.b)));
        return DARK_TILES + (LIGHT_TILES - DARK_TILES) * Math.min(1, light / ENOUGH);
    }

    /**
     * What it sees now is seen. { left: squares, rooms: not yet done, place: a number for the room it is in, goal: still to be seen, done: the
     * names of those finished just now or "", turn = { x, y }: a corner of this room in clear sight, but not before its eyes }.
     */
    KahluaTable look(Npc n, IsoPlayer body) {
        IsoCell cell = IsoWorld.instance.currentCell;
        IsoGridSquare here = body.getCurrentSquare();
        if (cell == null || here == null) return null;
        // No windows below the ground
        double day = ClimateManager.getInstance() == null || here.getZ() < 0 ? 0 : ClimateManager.getInstance().getDayLightStrength();
        double fx = body.getForwardDirectionX(), fy = body.getForwardDirectionY(), bestTurn = -2;
        int inside = search.at(here.getX(), here.getY(), here.getZ());
        Room mine = inside < 0 ? null : roomOf[inside];
        IsoGridSquare turn = null;
        int r = (int) LIGHT_TILES;
        for (int x = here.getX() - r; x <= here.getX() + r; x++) {
            for (int y = here.getY() - r; y <= here.getY() + r; y++) {
                int at = search.at(x, y, here.getZ());
                if (at < 0 || state[at] != UNSEEN && state[at] != SKIPPED) continue;
                double dx = x + 0.5 - body.getX(), dy = y + 0.5 - body.getY(), gap = Math.hypot(dx, dy);
                IsoGridSquare s = cell.getGridSquare(x, y, here.getZ());
                if (s == null || gap > LIGHT_TILES || gap > FELT_TILES && gap > reach(s, day)) continue;
                double ahead = gap < 0.01 ? 1 : (dx * fx + dy * fy) / gap;
                boolean before = gap <= FELT_TILES || ahead >= n.cone;
                if (!before && (state[at] != UNSEEN || roomOf[at] != mine || ahead <= bestTurn) || s != here && !Sight.sees(cell, body, s)) continue;
                if (before) {
                    seen(at);
                } else {
                    turn = s;
                    bestTurn = ahead;
                }
            }
        }
        StringBuilder done = new StringBuilder();
        int left = 0, open = 0;
        for (Room room : rooms) {
            left += room.left;
            if (room.left > 0) open++;
            else if (!room.told) {
                room.told = true;
                if (room.skipped == 0) done.append(done.isEmpty() ? "" : ", ").append(room.name);
            }
        }
        KahluaTable one = LuaManager.platform.newTable();
        one.rawset("left", (double) left);
        one.rawset("rooms", (double) open);
        one.rawset("place", (double) rooms.indexOf(mine));
        one.rawset("goal", goal >= 0 && state[goal] == UNSEEN);
        one.rawset("done", done.toString());
        if (turn != null) {
            KahluaTable to = LuaManager.platform.newTable();
            to.rawset("x", turn.getX() + 0.5);
            to.rawset("y", turn.getY() + 0.5);
            one.rawset("turn", to);
        }
        return one;
    }

    private void seen(int at) {
        Room room = roomOf[at];
        if (state[at] == UNSEEN) room.left--; else room.skipped--;
        state[at] = SEEN;
    }

    /** { x, y, z, room, cost, and when a shut door is on the way: door, near, far: squares }; nil: nothing more it gets to. */
    KahluaTable next(IsoPlayer body) {
        IsoGridSquare here = body.getCurrentSquare();
        goal = -1;
        Search.Found f = here == null ? null : search.nearest(here.getX(), here.getY(), here.getZ());
        if (f == null) return null;
        goal = search.at(f.goal()[0], f.goal()[1], f.goal()[2]);
        KahluaTable one = LuaManager.platform.newTable();
        one.rawset("x", (double) f.goal()[0]);
        one.rawset("y", (double) f.goal()[1]);
        one.rawset("z", (double) f.goal()[2]);
        one.rawset("room", roomOf[goal].name);
        one.rawset("cost", f.cost());
        if (f.near() != null) {
            IsoGridSquare near = get(f.near()[0], f.near()[1], f.near()[2]), far = get(f.far()[0], f.far()[1], f.far()[2]);
            one.rawset("door", near.getDoorTo(far));
            one.rawset("near", near);
            one.rawset("far", far);
        }
        return one;
    }

    /** It does not open. */
    void shut(IsoObject door) {
        shut.add(door);
    }

    /** It does not get to where it was going. */
    void skip() {
        if (goal < 0) return;
        int[] g = search.square(goal);
        for (int at = 0; at < state.length; at++) {
            if (state[at] != UNSEEN || roomOf[at] != roomOf[goal]) continue;
            int[] s = search.square(at);
            if (Math.hypot(s[0] - g[0], s[1] - g[1]) > SKIP_TILES) continue;
            state[at] = SKIPPED;
            roomOf[at].left--;
            roomOf[at].skipped++;
        }
        goal = -1;
    }

    /** { rooms, seen: how many of them all of it, missed: the names of the others or "" }. */
    KahluaTable result() {
        StringBuilder missed = new StringBuilder();
        int done = 0;
        for (Room room : rooms) {
            if (room.left + room.skipped == 0) done++;
            else missed.append(missed.isEmpty() ? "" : ", ").append(room.name).append(' ').append(room.left + room.skipped).append('/').append(room.all);
        }
        KahluaTable one = LuaManager.platform.newTable();
        one.rawset("rooms", (double) rooms.size());
        one.rawset("seen", (double) done);
        one.rawset("missed", missed.toString());
        return one;
    }

    // ----- the ways in -----

    /** Front doors of a house on the floor the body is on, seen or not: it walks round it until it has found one. { door, inside, outside, open, gap } */
    static KahluaTable entrances(IsoPlayer body, IsoBuilding building) {
        KahluaTable list = LuaManager.platform.newTable();
        int count = 0, z = (int) Math.floor(body.getZ());
        for (IsoRoom room : building.rooms) {
            for (IsoGridSquare a : room.squares) {
                if (a == null || a.getZ() != z || !a.isFree(false) || !Houses.indoors(a)) continue;
                for (int i = 0; i < 4; i++) {
                    IsoGridSquare b = get(a.getX() + (i == 0 ? 1 : i == 1 ? -1 : 0), a.getY() + (i == 2 ? 1 : i == 3 ? -1 : 0), z);
                    if (b == null || !b.isFree(false) || Houses.indoors(b) || !(a.getDoorTo(b) instanceof IsoDoor door) || !Houses.usable(door)) continue;
                    KahluaTable one = LuaManager.platform.newTable();
                    one.rawset("door", door);
                    one.rawset("inside", a);
                    one.rawset("outside", b);
                    one.rawset("open", door.IsOpen());
                    one.rawset("gap", gap(b, body));
                    list.rawset((double) ++count, one);
                }
            }
        }
        return list;
    }

    static KahluaTable places(IsoBuilding building, IsoGridSquare from, double apart, int many) {
        KahluaTable list = LuaManager.platform.newTable();
        List<IsoRoom> rooms = new ArrayList<>(building.rooms);
        int count = 0;
        for (int round = 0; round < 3; round++) {
            for (int i = rooms.size() - 1; i > 0; i--) Collections.swap(rooms, i, Rand.Next(i + 1));
            for (IsoRoom room : rooms) {
                List<IsoGridSquare> free = new ArrayList<>();
                for (IsoGridSquare s : room.squares) {
                    if (s != null && s.isFree(true) && !s.HasStairs() && Houses.indoors(s)
                        && (s.getZ() != from.getZ() || Math.hypot(s.getX() - from.getX(), s.getY() - from.getY()) >= apart)) free.add(s);
                }
                if (count >= many || free.isEmpty()) continue;
                list.rawset((double) ++count, free.get(Rand.Next(free.size())));
            }
        }
        return list;
    }
}
