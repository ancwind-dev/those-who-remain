package thosewhoremain;

import se.krka.kahlua.vm.KahluaTable;
import zombie.Lua.LuaManager;
import zombie.characters.AttachedItems.AttachedItems;
import zombie.characters.IsoPlayer;
import zombie.characters.SurvivorDesc;
import zombie.characters.WornItems.WornItems;
import zombie.inventory.InventoryItem;
import zombie.inventory.types.HandWeapon;
import zombie.inventory.types.InventoryContainer;
import zombie.iso.IsoCell;
import zombie.iso.IsoGridSquare;
import zombie.iso.IsoMovingObject;
import zombie.iso.IsoWorld;
import zombie.iso.objects.IsoDeadBody;
import zombie.iso.objects.IsoWorldInventoryObject;
import zombie.iso.weather.ClimateManager;

/** The dead that a body sees around it, and what anybody can see on them without touching them. For Remains.lua. */
final class Remains {
    /** So near it need not look that way. */
    private static final double FELT_TILES = 2.5;
    /** Nobody stands on a dead body when there is room beside it. */
    private static final double ON_IT = 1.5;

    private Remains() {}

    /**
     * { dead, box: what it has, x, y, z, gap, stand: the square to reach it from, human: it was no zombie, name, room,
     *  shown: bags and weapons that are to be seen on it }. On this floor, in clear sight and light enough.
     */
    static KahluaTable around(Npc n, IsoPlayer body, double radius) {
        KahluaTable list = LuaManager.platform.newTable();
        IsoCell cell = IsoWorld.instance.currentCell;
        IsoGridSquare here = body.getCurrentSquare();
        if (cell == null || here == null) return list;
        int count = 0, r = (int) Math.ceil(radius);
        for (int x = here.getX() - r; x <= here.getX() + r; x++) {
            for (int y = here.getY() - r; y <= here.getY() + r; y++) {
                IsoGridSquare s = cell.getGridSquare(x, y, here.getZ());
                if (s == null || s.getStaticMovingObjects().isEmpty()) continue;
                double dx = x + 0.5 - body.getX(), dy = y + 0.5 - body.getY(), gap = Math.hypot(dx, dy);
                if (gap > radius || !sees(n, body, cell, s, dx, dy, gap)) continue;
                IsoGridSquare stand = beside(cell, s, body);
                if (stand == null) continue;
                for (IsoMovingObject o : s.getStaticMovingObjects()) {
                    if (!(o instanceof IsoDeadBody dead) || dead.isAnimal() || dead.isOnHook() || dead.getContainer() == null) continue;
                    KahluaTable one = place(s, stand);
                    one.rawset("dead", dead);
                    one.rawset("box", dead.getContainer());
                    one.rawset("gap", gap);
                    one.rawset("human", !dead.isZombie());
                    one.rawset("name", name(dead));
                    one.rawset("shown", shown(dead));
                    list.rawset((double) ++count, one);
                }
            }
        }
        return list;
    }

    /** What lies on the ground around there: whoever dies drops what was in the hands. { item, x, y, z, stand, room }. */
    static KahluaTable litter(Npc n, IsoPlayer body, double atX, double atY, double radius) {
        KahluaTable list = LuaManager.platform.newTable();
        IsoCell cell = IsoWorld.instance.currentCell;
        IsoGridSquare here = body.getCurrentSquare();
        if (cell == null || here == null) return list;
        int count = 0;
        for (int x = (int) Math.floor(atX - radius); x <= Math.floor(atX + radius); x++) {
            for (int y = (int) Math.floor(atY - radius); y <= Math.floor(atY + radius); y++) {
                IsoGridSquare s = cell.getGridSquare(x, y, here.getZ());
                if (s == null || s.getWorldObjects().isEmpty() || Math.hypot(x + 0.5 - atX, y + 0.5 - atY) > radius || !Sight.sees(cell, body, s)) continue;
                IsoGridSquare stand = beside(cell, s, body);
                if (stand == null) continue;
                for (IsoWorldInventoryObject o : s.getWorldObjects()) {
                    if (o.getItem() == null) continue;
                    KahluaTable one = place(s, stand);
                    one.rawset("item", o.getItem());
                    list.rawset((double) ++count, one);
                }
            }
        }
        return list;
    }

    private static KahluaTable place(IsoGridSquare s, IsoGridSquare stand) {
        KahluaTable one = LuaManager.platform.newTable();
        one.rawset("x", s.getX() + 0.5);
        one.rawset("y", s.getY() + 0.5);
        one.rawset("z", (double) s.getZ());
        one.rawset("stand", stand);
        one.rawset("room", s.getRoom() == null || s.getRoom().getName() == null ? "open" : s.getRoom().getName());
        return one;
    }

    private static boolean sees(Npc n, IsoPlayer body, IsoCell cell, IsoGridSquare s, double dx, double dy, double gap) {
        if (gap > FELT_TILES) {
            if (dx * body.getForwardDirectionX() + dy * body.getForwardDirectionY() < n.cone * gap) return false;
            double day = ClimateManager.getInstance() == null || s.getZ() < 0 ? 0 : ClimateManager.getInstance().getDayLightStrength();
            if (gap > Survey.reach(s, s.getRoom() == null ? day / Survey.INDOORS : day)) return false;
        }
        return Sight.sees(cell, body, s);
    }

    private static IsoGridSquare beside(IsoCell cell, IsoGridSquare s, IsoPlayer body) {
        IsoGridSquare best = null;
        double least = 0;
        for (int i = 0; i < 5; i++) {
            IsoGridSquare a = cell.getGridSquare(s.getX() + (i == 1 ? 1 : i == 2 ? -1 : 0), s.getY() + (i == 3 ? 1 : i == 4 ? -1 : 0), s.getZ());
            if (a == null || !a.isFree(false) || a.HasStairs() || !Survey.touches(a, s)) continue;
            double cost = Math.hypot(a.getX() + 0.5 - body.getX(), a.getY() + 0.5 - body.getY()) + (a == s ? ON_IT : 0);
            if (best == null || cost < least) {
                best = a;
                least = cost;
            }
        }
        return best;
    }

    private static String name(IsoDeadBody dead) {
        SurvivorDesc desc = dead.isZombie() ? null : dead.getDescriptor();
        if (desc == null || desc.getForename() == null) return dead.isZombie() ? "a zombie" : "somebody";
        return (desc.getForename() + " " + (desc.getSurname() == null ? "" : desc.getSurname())).trim();
    }

    private static KahluaTable shown(IsoDeadBody dead) {
        KahluaTable list = LuaManager.platform.newTable();
        int count = 0;
        WornItems worn = dead.getWornItems();
        for (int i = 0; worn != null && i < worn.size(); i++) count = add(list, count, dead, worn.getItemByIndex(i));
        AttachedItems hung = dead.getAttachedItems();
        for (int i = 0; hung != null && i < hung.size(); i++) count = add(list, count, dead, hung.getItemByIndex(i));
        return list;
    }

    /** Somebody may have taken it already. */
    private static int add(KahluaTable list, int count, IsoDeadBody dead, InventoryItem item) {
        if (!(item instanceof InventoryContainer) && !(item instanceof HandWeapon) || !dead.getContainer().contains(item)) return count;
        list.rawset((double) ++count, item);
        return count;
    }
}
