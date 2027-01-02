package thosewhoremain;

import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.IdentityHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import se.krka.kahlua.vm.KahluaTable;
import zombie.Lua.LuaManager;
import zombie.characters.IsoPlayer;
import zombie.core.properties.IsoPropertyType;
import zombie.core.properties.PropertyContainer;
import zombie.iso.IsoCell;
import zombie.iso.IsoGridSquare;
import zombie.iso.IsoWorld;
import zombie.iso.areas.IsoBuilding;
import zombie.iso.areas.IsoRoom;
import zombie.iso.objects.IsoDoor;
import zombie.iso.objects.IsoWindow;

/** What a body sees of the houses around it: ways in, and once inside the places to keep out of sight. For Shelter.lua. */
final class Houses {
    /** So many places to hide are named, no two of them closer to each other than this. */
    private static final int PLACES = 5;
    private static final double APART = 2.5;
    /** Further from doors and windows than this is no better. */
    private static final double DEEP = 6;
    /** A room without any way in from outside, and one that is not the first, are worth so many tiles more. */
    private static final double WINDOWLESS = 3, OTHER_ROOM = 2;
    private static final double PER_TILE = 0.25;
    /** Front doors are what they beat on: nearer than so many tiles to one, each tile takes away so much. */
    private static final double DOOR_TILES = 5, BY_DOOR = 2;

    private Houses() {}

    /**
     * Front doors it can see from where it stands, or, once in a house, all of that one: a list of
     * { door, building, inside, outside: squares, open, gap: tiles to the outside, rooms, beaten: a zombie beats on it, from
     * either side, which is to be heard }. Whether a shut one is locked nobody can see, so it is not told. Garage and double doors are left out: too slow, and too wide.
     */
    static KahluaTable doors(IsoPlayer body, double radius) {
        KahluaTable list = LuaManager.platform.newTable();
        IsoGridSquare here = body.getCurrentSquare();
        if (here != null) scan(here, body, radius, true, false, list, null);
        return list;
    }

    /**
     * For the self-test: as doors, in sight or not, but only those that lead to nobody, each with "start": a
     * square some tiles before it, out in the open and with the door in sight. locked: also those that do not open, and
     * that is most of them; the scene unlocks the one it takes.
     */
    static KahluaTable fronts(IsoPlayer from, double radius, boolean locked) {
        KahluaTable list = LuaManager.platform.newTable();
        IsoGridSquare here = from.getCurrentSquare();
        if (here != null) scan(here, from, radius, false, locked, list, null);
        return list;
    }

    /** What is wrong with the houses that have a floor above, or a basement, for a scene. */
    static String rare(IsoPlayer from, double radius, boolean below) {
        IsoGridSquare here = from.getCurrentSquare();
        Map<IsoBuilding, String> why = new IdentityHashMap<>();
        if (here != null) scan(here, from, radius, false, true, LuaManager.platform.newTable(), why);
        why.keySet().removeIf(b -> b.getDef() == null || (below ? Survey.cellars(b).isEmpty() : b.getDef().getMaxLevel() < 1));
        return why.size() + " of them with a door in " + (int) radius + " tiles" + (why.isEmpty() ? "" : ": " + String.join("; ", why.values()));
    }

    /** What is wrong with this door for a scene, or null. */
    private static String unfit(IsoCell cell, IsoBuilding building, IsoDoor door, boolean locked, boolean beaten, IsoGridSquare start) {
        if (beaten) return "beaten on";
        if (!locked && (door.isLocked() || door.isLockedByKey())) return "locked";
        if (Sight.inhabited(cell, building)) return "zombies in there";
        if (start == null) return "no open place before it";
        return Sight.quiet(cell, start, 6) ? null : "zombies before it";
    }

    private static final double START_NEAR = 5, START_FAR = 8;

    private static IsoGridSquare start(IsoCell cell, IsoGridSquare inside, IsoGridSquare outside) {
        IsoGridSquare best = null;
        double bestScore = 0;
        for (int x = outside.getX() - (int) START_FAR; x <= outside.getX() + (int) START_FAR; x++) {
            for (int y = outside.getY() - (int) START_FAR; y <= outside.getY() + (int) START_FAR; y++) {
                IsoGridSquare s = cell.getGridSquare(x, y, outside.getZ());
                double gap = Math.hypot(x - outside.getX(), y - outside.getY());
                if (s == null || gap < START_NEAR || gap > START_FAR || s.getRoom() != null || !s.isFree(false) || !Sight.clear(cell, s, outside)) continue;
                double score = gap + Math.hypot(x - inside.getX(), y - inside.getY());       // straight before the door
                if (best == null || score > bestScore) {
                    best = s;
                    bestScore = score;
                }
            }
        }
        return best;
    }

    private static void scan(IsoGridSquare here, IsoPlayer body, double radius, boolean seen, boolean locked, KahluaTable list, Map<IsoBuilding, String> why) {
        IsoCell cell = IsoWorld.instance.currentCell;
        if (cell == null) return;
        // A scene begins on the ground, wherever the player stands
        int count = 0, r = (int) radius, level = seen ? here.getZ() : 0;
        for (int x = here.getX() - r; x <= here.getX() + r; x++) {
            for (int y = here.getY() - r; y <= here.getY() + r; y++) {
                IsoGridSquare square = cell.getGridSquare(x, y, level);
                IsoDoor door = square == null ? null : square.getIsoDoor();
                if (door == null || !usable(door)) continue;
                IsoGridSquare other = door.getOppositeSquare();
                if (other == null || indoors(square) == indoors(other)) continue;
                boolean into = indoors(square);
                IsoGridSquare inside = into ? square : other, outside = into ? other : square;
                IsoBuilding building = inside.getBuilding();
                if (!inside.isFree(false) || !outside.isFree(false)) continue;
                double gap = Math.hypot(outside.getX() + 0.5 - body.getX(), outside.getY() + 0.5 - body.getY());
                if (gap > radius) continue;
                boolean beaten = Sight.beaten(cell, square);
                IsoGridSquare start = null;
                if (seen) {
                    if (building != here.getBuilding() && !Sight.sees(cell, body, outside)) continue;
                } else {
                    start = start(cell, inside, outside);
                    String unfit = unfit(cell, building, door, locked, beaten, start);
                    if (why != null) why.merge(building, outside.getX() + "," + outside.getY() + " " + (unfit == null ? "fits" : unfit), (a, b) -> a + ", " + b);
                    if (unfit != null) continue;
                }
                KahluaTable one = LuaManager.platform.newTable();
                one.rawset("door", door);
                one.rawset("building", building);
                one.rawset("inside", inside);
                one.rawset("outside", outside);
                one.rawset("open", door.IsOpen());
                one.rawset("gap", gap);
                one.rawset("rooms", (double) building.getRoomsNumber());
                one.rawset("beaten", beaten);
                if (start != null) one.rawset("start", start);
                list.rawset((double) ++count, one);
            }
        }
    }

    /** The houses around with a door it could go to: { building, inside, gap, rooms, x, y: always the same for a house }. Of each the nearest door. */
    static KahluaTable about(IsoPlayer body, double radius) {
        KahluaTable list = LuaManager.platform.newTable();
        IsoCell cell = IsoWorld.instance.currentCell;
        IsoGridSquare here = body.getCurrentSquare();
        if (cell == null || here == null) return list;
        Map<IsoBuilding, KahluaTable> found = new IdentityHashMap<>();
        int r = (int) radius;
        for (int x = here.getX() - r; x <= here.getX() + r; x++) {
            for (int y = here.getY() - r; y <= here.getY() + r; y++) {
                IsoGridSquare square = cell.getGridSquare(x, y, here.getZ());
                IsoDoor door = square == null ? null : square.getIsoDoor();
                IsoGridSquare other = door == null || !usable(door) ? null : door.getOppositeSquare();
                if (other == null || indoors(square) == indoors(other)) continue;
                IsoGridSquare inside = indoors(square) ? square : other;
                IsoBuilding building = inside.getBuilding();
                double gap = Math.hypot(x + 0.5 - body.getX(), y + 0.5 - body.getY());
                KahluaTable before = found.get(building);
                if (gap > radius || building.getDef() == null || !inside.isFree(false) || before != null && (Double) before.rawget("gap") <= gap) continue;
                KahluaTable one = before != null ? before : LuaManager.platform.newTable();
                one.rawset("building", building);
                one.rawset("inside", inside);
                one.rawset("gap", gap);
                one.rawset("rooms", (double) building.getRoomsNumber());
                one.rawset("x", (double) building.getDef().getX());
                one.rawset("y", (double) building.getDef().getY());
                if (before != null) continue;
                found.put(building, one);
                list.rawset((double) found.size(), one);
            }
        }
        return list;
    }

    /** The game's own isExterior() knows no door under the roof of a porch. */
    static boolean indoors(IsoGridSquare square) {
        return square.getBuilding() != null && (square.getRoom().getRoomDef() == null || !square.getRoom().getRoomDef().isEmptyOutside());
    }

    static boolean usable(IsoDoor door) {
        if (door.isDestroyed() || door.isBarricaded() || door.isHoppable() || door.isObstructed()) return false;
        if (door.getSprite() == null) return false;
        PropertyContainer props = door.getSprite().getProperties();
        return !props.has(IsoPropertyType.GARAGE_DOOR) && !props.has(IsoPropertyType.DOUBLE_DOOR);
    }

    /** Squares of the house it is in, the best first: far from doors and windows, in another room, not too long a walk. */
    static KahluaTable hideouts(IsoPlayer body, double radius) {
        KahluaTable list = LuaManager.platform.newTable();
        IsoCell cell = IsoWorld.instance.currentCell;
        IsoGridSquare here = body.getCurrentSquare();
        if (cell == null || here == null || here.getBuilding() == null) return list;
        IsoBuilding building = here.getBuilding();
        List<double[]> openings = new ArrayList<>(), doors = new ArrayList<>();
        Set<IsoRoom> open = new HashSet<>();
        List<IsoGridSquare> squares = new ArrayList<>();
        int r = (int) radius;
        for (int x = here.getX() - r; x <= here.getX() + r; x++) {
            for (int y = here.getY() - r; y <= here.getY() + r; y++) {
                IsoGridSquare square = cell.getGridSquare(x, y, here.getZ());
                if (square == null) continue;
                if (square.getBuilding() == building && square.getRoom() != null && square.isFree(false)) squares.add(square);
                IsoWindow window = square.getWindow();
                if (window != null) opening(square, window.getOppositeSquare(), window.isNorth(), building, openings, open);
                IsoDoor door = square.getIsoDoor();
                if (door != null) opening(square, door.getOppositeSquare(), door.isNorth(), building, doors, open);
            }
        }
        openings.addAll(doors);
        // Only where it gets to without leaving the house: by the door it has just shut it would run into their arms (0.9.5)
        Map<IsoGridSquare, Integer> steps = indoors(here, building, r);
        squares.removeIf(s -> !steps.containsKey(s) || steps.get(s) > DETOUR * Math.hypot(s.getX() - here.getX(), s.getY() - here.getY()) + DETOUR_MORE);
        List<Place> places = new ArrayList<>();
        for (IsoGridSquare s : squares) {
            double x = s.getX() + 0.5, y = s.getY() + 0.5, near = DEEP, door = DOOR_TILES;
            for (double[] o : openings) near = Math.min(near, Math.hypot(o[0] - x, o[1] - y));
            for (double[] o : doors) door = Math.min(door, Math.hypot(o[0] - x, o[1] - y));
            places.add(new Place(s, near + (open.contains(s.getRoom()) ? 0 : WINDOWLESS) + (s.getRoom() == here.getRoom() ? 0 : OTHER_ROOM)
                - BY_DOOR * (DOOR_TILES - door) - PER_TILE * Math.hypot(body.getX() - x, body.getY() - y)));
        }
        places.sort((a, b) -> Double.compare(b.score, a.score));
        List<IsoGridSquare> chosen = new ArrayList<>();
        for (Place p : places) {
            if (chosen.size() >= PLACES) break;
            boolean apart = true;
            for (IsoGridSquare c : chosen) apart &= Math.hypot(c.getX() - p.square.getX(), c.getY() - p.square.getY()) >= APART;
            if (!apart) continue;
            chosen.add(p.square);
            list.rawset((double) chosen.size(), p.square);
        }
        return list;
    }

    /** The pathfinder takes the shorter way, also when that leads round outside: no place with a long way to it indoors. */
    private static final double DETOUR = 1.8;
    private static final int DETOUR_MORE = 4;

    /** Steps to every square of the house on this floor that can be reached from here without going outside. */
    private static Map<IsoGridSquare, Integer> indoors(IsoGridSquare here, IsoBuilding building, int radius) {
        Map<IsoGridSquare, Integer> steps = new IdentityHashMap<>();
        ArrayDeque<IsoGridSquare> open = new ArrayDeque<>();
        steps.put(here, 0);
        open.add(here);
        while (!open.isEmpty()) {
            IsoGridSquare a = open.poll();
            for (int i = 0; i < 4; i++) {
                int x = a.getX() + (i == 0 ? 1 : i == 1 ? -1 : 0), y = a.getY() + (i == 2 ? 1 : i == 3 ? -1 : 0);
                if (Math.abs(x - here.getX()) > radius || Math.abs(y - here.getY()) > radius) continue;
                IsoGridSquare b = IsoWorld.instance.currentCell.getGridSquare(x, y, here.getZ());
                if (b == null || b.getBuilding() != building || steps.containsKey(b) || !b.isFree(false)) continue;
                if (Survey.between(a, b, Set.of()) == Search.WALL) continue;
                steps.put(b, steps.get(a) + 1);
                open.add(b);
            }
        }
        return steps;
    }

    private record Place(IsoGridSquare square, double score) {}

    /** A door or a window between this house and what is not this house; those between two rooms do not count. */
    private static void opening(IsoGridSquare a, IsoGridSquare b, boolean north, IsoBuilding building, List<double[]> openings, Set<IsoRoom> open) {
        if (b == null || (a.getBuilding() == building) == (b.getBuilding() == building)) return;
        openings.add(new double[] { a.getX() + (north ? 0.5 : 0), a.getY() + (north ? 0 : 0.5) });
        open.add((a.getBuilding() == building ? a : b).getRoom());
    }
}
