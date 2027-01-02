package thosewhoremain;

import java.nio.file.Path;
import java.util.Locale;
import me.zed_0xff.zombie_buddy.Exposer;
import se.krka.kahlua.vm.KahluaTable;
import zombie.Lua.LuaManager;
import zombie.ZomboidFileSystem;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoPlayer;
import zombie.characters.IsoZombie;
import zombie.core.Core;
import zombie.inventory.InventoryItem;
import zombie.iso.IsoGridSquare;
import zombie.iso.IsoObject;
import zombie.iso.IsoWorld;
import zombie.iso.areas.IsoBuilding;

/**
 * The only Java class Lua sees (global RemainNative). API_VERSION grows when a method is added or changed; Lua checks
 * it once at start. Numbers are doubles.
 */
@Exposer.LuaClass
public final class RemainNative {
    public static final int API_VERSION = 27;

    /** The save whose NPCs were read: nothing is written anywhere else. */
    private static Path folder;
    private static double stored;
    private static final Frames FRAMES = new Frames();
    private static boolean measuring;

    private RemainNative() {}

    public static double apiVersion() {
        return API_VERSION;
    }

    public static String version() {
        return State.version;
    }

    public static boolean isReady() {
        return State.ready;
    }

    /** Why the start failed, or null. */
    public static String startError() {
        return State.error;
    }

    /** PZ_Optimization in one line for the journal and the measurements. */
    public static String pzopt() {
        PzOpt p = State.pzopt;
        return p == null || !p.installed ? "not installed" : (p.active ? "active" : "installed, not active") + ", revision " + p.revision;
    }

    /** What the patch audit found wrong at start, one per line, or "". */
    public static String patchProblems() {
        StringBuilder out = new StringBuilder();
        for (PatchAudit.Entry e : State.audit) {
            if (e.problem() != null) out.append(out.isEmpty() ? "" : "; ").append(e.target()).append(": ").append(e.problem());
        }
        return out.toString();
    }

    // ----- bodies -----

    /** A new NPC body standing on a loaded, free square, or null (then lastError says why). No clothes, empty hands. */
    public static IsoPlayer spawn(double x, double y, double z, boolean female) {
        try {
            return Bodies.spawn((int) Math.floor(x), (int) Math.floor(y), (int) Math.floor(z), female);
        } catch (Throwable t) {
            Bodies.lastError = "spawn failed: " + t;
            Log.error("spawn failed", t);
            return null;
        }
    }

    public static String lastError() {
        return Bodies.lastError;
    }

    /** Take a body out of the world without a trace. */
    public static void despawn(IsoPlayer body) {
        try {
            Bodies.despawn(body);
        } catch (Throwable t) {
            Log.error("despawn failed", t);
        }
    }

    public static boolean isBody(IsoPlayer body) {
        return Bodies.isBody(body);
    }

    public static double count() {
        return Bodies.bodies().size();
    }

    /** Forget bodies that left the world; how many. */
    public static double sweep() {
        return Bodies.sweep();
    }

    /** Forget all bodies: another save is being loaded. */
    public static void reset() {
        Bodies.reset();
    }

    /** "walk", "run" or "sprint". */
    public static void pace(IsoPlayer body, String pace) {
        Bodies.pace(body, pace);
    }

    /** Take this in the hand, or in both; what was there stays with the things. null: empty hands. */
    public static void equip(IsoPlayer body, InventoryItem item, boolean both) {
        Bodies.equip(body, item, both);
    }

    /** For tests: so much is left of the weapon in its hand from now on. 0: it breaks, with all the game makes of that. */
    public static void wear(IsoPlayer body, double condition) {
        Bodies.wear(body, (int) condition);
    }

    /** Whether others push the body aside, and it them. */
    public static void solid(IsoPlayer body, boolean on) {
        body.setSolid(on);
    }

    // ----- fighting -----

    /** Face this one from now on, weapon raised; null: no longer. While the body walks along a path it does neither. */
    public static void stance(IsoPlayer body, IsoGameCharacter foe) {
        Npc n = Bodies.npc(body);
        if (n != null) Fight.stance(n, foe);
    }

    /** The weapon raised with nobody to fight, looking there; not while it walks or its hands are busy. */
    public static void guard(IsoPlayer body, double x, double y) {
        Npc n = Bodies.npc(body);
        if (n != null) Fight.guard(n, (float) x, (float) y);
    }

    /** Like that through the house it surveys, to this square, see Fight.creep: "on", "there" or "none". */
    public static String creep(IsoPlayer body, double x, double y, double z) {
        Npc n = Bodies.npc(body);
        return n == null ? "none" : Fight.creep(n, body, (int) x, (int) y, (int) z);
    }

    /** The weapon down again. */
    public static void atEase(IsoPlayer body) {
        Npc n = Bodies.npc(body);
        if (n != null) Fight.ease(n);
    }

    /** Steps in the stance until told otherwise: ahead 1 closer to the foe, -1 back; side 1 or -1 round it. */
    public static void step(IsoPlayer body, double ahead, double side) {
        Npc n = Bodies.npc(body);
        if (n == null) return;
        n.ahead = (float) ahead;
        n.side = (float) side;
    }

    /** Strike, or shoot, within the next moment, as soon as the game lets it. shove: with the hands, one on the ground is kicked. */
    public static void strike(IsoPlayer body, boolean shove) {
        Npc n = Bodies.npc(body);
        if (n != null) Fight.wish(n, shove, 0);
    }

    /** The same, but it is to land when the foe has come this near: begun a moment earlier the faster that one comes. */
    public static void meet(IsoPlayer body, boolean shove, double reach) {
        Npc n = Bodies.npc(body);
        if (n != null) Fight.wish(n, shove, reach);
    }

    /** One on the ground: walk up to it, weapon down, until it is this near; 0: in the stance. True: still on the way. */
    public static boolean walkUp(IsoPlayer body, double near) {
        Npc n = Bodies.npc(body);
        return n != null && Fight.walkUp(n, body, near);
    }

    /** A zombie that is after somebody and runs. */
    public static boolean runs(IsoGameCharacter foe) {
        return Sight.runs(foe);
    }

    /** How often it has struck so far. */
    public static double strikes(IsoPlayer body) {
        Npc n = Bodies.npc(body);
        return n == null ? 0 : n.strikes;
    }

    /** How many of them came to where a blow lands, whether they met somebody or not: the rest was cut short. */
    public static double landed(IsoPlayer body) {
        Npc n = Bodies.npc(body);
        return n == null ? 0 : n.landed;
    }

    /** In the middle of a blow. */
    public static boolean striking(IsoPlayer body) {
        return Fight.striking(body);
    }

    /** "stands", "falls" (no blow gets at it, zombies only) or "lies". */
    public static String posture(IsoGameCharacter foe) {
        return Down.posture(foe);
    }

    /** A foe on the ground: look and step to its hips from now on, or to its head again. */
    public static void hips(IsoPlayer body, boolean on) {
        Npc n = Bodies.npc(body);
        if (n != null) n.hips = on;
    }

    /** What a blow with the foot, or with the weapon, would meet of the foe on the ground: "head", "body", "legs" or "". */
    public static String under(IsoPlayer body, boolean foot) {
        Npc n = Bodies.npc(body);
        return n == null ? "" : Down.under(body, n.foe, foot);
    }

    /** From the foot to the nearest one on the ground in front, -1 when there is none: the game stomps below 0.6. */
    public static double footGap(IsoPlayer body) {
        return Down.footGap(body);
    }

    /** So many zombies on their feet are this close. */
    public static double standing(IsoPlayer body, double radius) {
        return Sight.standing(Bodies.npc(body), body, radius);
    }

    /** The zombies it sees or hears itself, up to so far away: a list of { z, gap, me, speed, stands }, see Sight.noticed. */
    public static KahluaTable noticed(IsoPlayer body, double radius) {
        return Sight.noticed(Bodies.npc(body), body, radius);
    }

    /** Front doors around, see Houses.doors. */
    public static KahluaTable doors(IsoPlayer body, double radius) {
        return Houses.doors(body, radius);
    }

    /** For the self-test: front doors, and where to start before them, see Houses.fronts. */
    public static KahluaTable fronts(IsoPlayer from, double radius, boolean locked) {
        return Houses.fronts(from, radius, locked);
    }

    /** For the journal: the houses with a floor above, or with a basement, and why a scene cannot begin at their doors. */
    public static String rare(IsoPlayer from, double radius, boolean below) {
        return Houses.rare(from, radius, below);
    }

    /** The basements of this house, a list, see Survey.cellars. */
    public static KahluaTable cellars(IsoBuilding building) {
        KahluaTable list = LuaManager.platform.newTable();
        int count = 0;
        for (IsoBuilding cellar : Survey.cellars(building)) list.rawset((double) ++count, cellar);
        return list;
    }

    /** What it hears and does not see: { x, y, gap, what, inside }, or nil, see Sight.sound. */
    public static KahluaTable sound(IsoPlayer body) {
        return Sight.sound(Bodies.npc(body), body);
    }

    /** What of this human it gets to see at the moment, see Senses.glimpse; nil: there is something in between. */
    public static KahluaTable glimpse(IsoPlayer body, IsoPlayer who) {
        return Senses.glimpse(Bodies.npc(body), body, who);
    }

    /**
     * Where to go about somebody it takes to be at x, y, z, looking towards fx, fy: see Places.find. kind: "follow", "hide" or
     * "leave". The best first.
     */
    public static KahluaTable places(IsoPlayer body, String kind, double x, double y, double z, double fx, double fy) {
        return Places.find(body, kind, x, y, z, fx, fy);
    }

    /** How loud a noise of the game is for it, 0 to 1, see Senses.hears. */
    public static double hears(IsoPlayer body, double x, double y, double z, double radius) {
        return Senses.hears(body, x, y, z, radius);
    }

    /** Another direction to look: { x, y }, or nil. */
    public static KahluaTable lookout(IsoPlayer body) {
        return Sight.lookout(body);
    }

    /** For tests: this zombie has seen this body just now, and goes for it as it would by itself. */
    public static void sic(IsoZombie zombie, IsoPlayer body) {
        Sight.sic(zombie, body);
    }

    /** For the self-test: nothing solid between the body and this square, whichever way it looks. */
    public static boolean overlooks(IsoPlayer body, IsoGridSquare square) {
        return Sight.sees(IsoWorld.instance.currentCell, body, square);
    }

    /** Squares to hide on in the house it is in, the best first. */
    public static KahluaTable hideouts(IsoPlayer body, double radius) {
        return Houses.hideouts(body, radius);
    }

    // ----- going through a house: Survey -----

    /** Its front doors, see Survey.entrances. */
    public static KahluaTable entrances(IsoPlayer body, IsoBuilding building) {
        return Survey.entrances(body, building);
    }

    /** Begin, or with again from the beginning: { rooms, squares, big, near }, or nil. */
    public static KahluaTable surveyBegin(IsoPlayer body, IsoBuilding building, boolean again) {
        Npc n = Bodies.npc(body);
        return n == null || building == null ? null : Survey.begin(n, body, building, again);
    }

    /** A few times a second while it goes through the house, see Survey.look; nil: it has not begun. */
    public static KahluaTable surveyLook(IsoPlayer body) {
        Npc n = Bodies.npc(body);
        return n == null || n.survey == null ? null : n.survey.look(n, body);
    }

    /** Where to go now, see Survey.next; nil: nowhere. */
    public static KahluaTable surveyNext(IsoPlayer body) {
        Npc n = Bodies.npc(body);
        return n == null || n.survey == null ? null : n.survey.next(body);
    }

    /** The way to a door outside without going through the house, see Survey.around; nil: none known. */
    public static KahluaTable surveyAround(IsoPlayer body, IsoGridSquare to) {
        Npc n = Bodies.npc(body);
        return n == null || n.survey == null || to == null ? null : n.survey.around(body, to);
    }

    public static void surveyShut(IsoPlayer body, IsoObject door) {
        Npc n = Bodies.npc(body);
        if (n != null && n.survey != null) n.survey.shut(door);
    }

    public static void surveySkip(IsoPlayer body) {
        Npc n = Bodies.npc(body);
        if (n != null && n.survey != null) n.survey.skip();
    }

    /** What things are kept in there, as far as it has seen the house, or all of it: see Survey.stores; nil: it has not begun. */
    public static KahluaTable stores(IsoPlayer body, boolean all) {
        Npc n = Bodies.npc(body);
        return n == null || n.survey == null ? null : n.survey.stores(body, all);
    }

    /** What lies about there, as far as it has seen the house, see Survey.lying; nil: it has not begun. */
    public static KahluaTable lying(IsoPlayer body) {
        Npc n = Bodies.npc(body);
        return n == null || n.survey == null ? null : n.survey.lying(body);
    }

    /** The dead it sees around it, see Remains.around. */
    public static KahluaTable dead(IsoPlayer body, double radius) {
        Npc n = Bodies.npc(body);
        return n == null ? null : Remains.around(n, body, radius);
    }

    /** What lies on the ground around there, see Remains.litter. */
    public static KahluaTable litter(IsoPlayer body, double x, double y, double radius) {
        Npc n = Bodies.npc(body);
        return n == null ? null : Remains.litter(n, body, x, y, radius);
    }

    /** The houses around, see Houses.about. */
    public static KahluaTable houses(IsoPlayer body, double radius) {
        return Houses.about(body, radius);
    }

    /** What came of it, see Survey.result, and it is forgotten; nil: there was none. */
    public static KahluaTable surveyEnd(IsoPlayer body) {
        Npc n = Bodies.npc(body);
        if (n == null || n.survey == null) return null;
        KahluaTable result = n.survey.result();
        n.survey = null;
        return result;
    }

    /** For the scene: so many squares in the rooms of a house, each in another one as long as there are, none near that square. */
    public static KahluaTable roomPlaces(IsoBuilding building, IsoGridSquare from, double apart, double many) {
        return Survey.places(building, from, apart, (int) many);
    }

    /** So many zombies are to be heard, walls or not, see Sight.heard. */
    public static double heard(IsoPlayer body, double radius) {
        return Sight.heard(body, radius);
    }

    /** Pain in hands and arms: weakens a weapon, not a stomp. */
    public static double armPain(IsoPlayer body) {
        return Down.armPain(body);
    }

    /** With the gun in its hand: so many of a hundred shots at this one would hit now. -1: no shot at it from here. */
    public static double chance(IsoPlayer body, IsoGameCharacter foe) {
        return Shot.chance(body, foe);
    }

    /** Clothes, a holster: worn from now on, together with the rest. */
    public static void putOn(IsoPlayer body, InventoryItem item) {
        try {
            Look.putOn(body, item);
        } catch (Throwable t) {
            Log.error("could not put on " + (item == null ? "nothing" : item.getType()), t);
        }
    }

    /** Nothing stands on the straight line between them. */
    public static boolean clearWay(IsoPlayer body, IsoGameCharacter foe) {
        return Fight.clear(body, foe);
    }

    // ----- looks -----

    /** The game's outfit of that name for the age of this world. */
    public static String outfitForNow(String outfit) {
        return Look.forNow(outfit);
    }

    public static boolean dress(IsoPlayer body, String outfit) {
        try {
            return Look.dress(body, outfit);
        } catch (Throwable t) {
            Log.error("could not dress in " + outfit, t);
            return false;
        }
    }

    /** These items instead of what it wore; returns the names of those the game does not have, "" when all is well. */
    public static String dressIn(IsoPlayer body, KahluaTable names) {
        try {
            return Look.dressIn(body, names);
        } catch (Throwable t) {
            Log.error("could not dress", t);
            return "all of them, see the java log";
        }
    }

    /** Hair, beard and skin after so long: stage 1 to 4. */
    public static void groom(IsoPlayer body, double stage, boolean wild) {
        try {
            Look.groom(body, (int) stage, wild);
        } catch (Throwable t) {
            Log.error("could not do the hair", t);
        }
    }

    public static void wearOut(IsoPlayer body, double dirt, double blood, double holes) {
        try {
            Look.wearOut(body, (int) dirt, (int) blood, (int) holes);
        } catch (Throwable t) {
            Log.error("could not make the clothes dirty", t);
        }
    }

    // ----- zombies -----

    /** Call a few times a second: how many zombies are after the body. */
    public static double look(IsoPlayer body, double radius) {
        Npc n = Bodies.npc(body);
        return n == null ? 0 : Sight.look(n, body, radius);
    }

    /** The closest zombies, what they do and whom they want, or "". */
    public static String threats(IsoPlayer body, double radius) {
        return Sight.threats(body, radius);
    }

    /** How many zombies still want a body that has left the world: must be 0. */
    public static double strays() {
        return Sight.strays();
    }

    // ----- the save -----

    /** The whole body as something to keep, or null (then lastError says why). */
    public static Packed pack(IsoPlayer body) {
        try {
            return Bodies.pack(body);
        } catch (Throwable t) {
            Bodies.lastError = "pack failed: " + t;
            Log.error("pack failed", t);
            return null;
        }
    }

    /** A packed body back in the world at that place, or null (then lastError says why). */
    public static IsoPlayer unpack(Packed packed, double x, double y, double z) {
        try {
            return Bodies.unpack(packed, (float) x, (float) y, (float) z);
        } catch (Throwable t) {
            Bodies.lastError = "unpack failed: " + t;
            Log.error("unpack failed", t);
            return null;
        }
    }

    public static double packedBytes(Packed packed) {
        return packed == null ? 0 : packed.bytes.length;
    }

    private static Path saveFolder() {
        return Path.of(ZomboidFileSystem.instance.getCurrentSaveDir());
    }

    /**
     * The NPCs kept in this save: a list of tables, each with its packed body as "body"; null when there are none.
     * lastError then says what could not be read, or is null.
     */
    public static KahluaTable recall() {
        Bodies.lastError = null;
        folder = null;
        try {
            Path here = saveFolder();
            Store.Found found = Store.read(here, LuaManager.platform::newTable);
            folder = here;   // only now: a file that can be neither read nor put aside is not written over
            if (found == null) return null;
            if (!found.trouble().isEmpty()) Bodies.lastError = found.trouble();
            return found.records();
        } catch (Throwable t) {
            Bodies.lastError = "recall failed: " + t;
            Log.error("recall failed", t);
            return null;
        }
    }

    /** Write such a list into the folder of the save: "" when done, otherwise why not. */
    public static String store(KahluaTable records) {
        try {
            if (Core.getInstance().isNoSave()) return "this game is not saved at all";
            if (folder == null) return "the file of this save could not be read";
            if (!folder.equals(saveFolder())) return "another save is open";
            byte[] bytes = Store.encode(records, IsoWorld.getWorldVersion());
            Store.write(folder, bytes);
            stored = bytes.length;
            return "";
        } catch (Throwable t) {
            Log.error("store failed", t);
            return "store failed: " + t;
        }
    }

    public static double storedBytes() {
        return stored;
    }

    // ----- for the journal, the self-test and the measurements -----

    /** Once per tick, from Lua. */
    public static void tick() {
        Clock.tick();
        Bodies.checkPlayer();
        if (measuring) FRAMES.frame(System.nanoTime());
    }

    /** How often one of ours was "the player" or in front of the camera: must be 0. */
    public static double leaks() {
        return Bodies.leaks;
    }

    public static void measureBegin() {
        measuring = true;
        FRAMES.begin(System.nanoTime(), Bodies.nanos, Bodies.updates);
    }

    /** The result as one line. */
    public static String measureEnd() {
        measuring = false;
        return FRAMES.end(Bodies.nanos, Bodies.updates);
    }

    /** What stands around the player, and what is left of the bodies taken away. */
    public static String scene() {
        return Bodies.scene();
    }

    /** Ask the memory to give up what nobody holds; a few seconds later kept() tells how many removed bodies are left. */
    public static void collect() {
        Bodies.collect();
    }

    public static double kept() {
        return Bodies.kept();
    }

    /** Look at the zombies around for their own log, and fetch its lines; null when there are no more. */
    public static void watch() {
        try {
            Watch.look();
        } catch (Throwable t) {
            Log.error("the log of the zombies", t);
        }
    }

    public static String takeZombie() {
        return Watch.take();
    }

    /** How often this body was updated and drawn. */
    public static double updates(IsoPlayer body) {
        Npc n = Bodies.npc(body);
        return n == null ? 0 : n.updates;
    }

    public static double draws(IsoPlayer body) {
        Npc n = Bodies.npc(body);
        return n == null ? 0 : n.draws;
    }

    /** Whether the body is updated, drawn, solid and mortal: one line for the log. */
    public static String describe(IsoPlayer body) {
        return Bodies.describe(body);
    }

    /** Journal lines written by the Java side, one per call, oldest first; null when there are no more. */
    public static String takeNote(IsoPlayer body) {
        Npc n = Bodies.npc(body);
        return n == null ? null : n.notes.pollFirst();
    }

    /** The same for warnings and errors that belong to nobody. */
    public static String takeNews() {
        return Log.take();
    }

    /** One line for the log: bodies, cost per update, calls of every patch. */
    public static String report() {
        double ms = Bodies.updates == 0 ? 0 : Bodies.nanos / 1e6 / Bodies.updates;
        return String.format(Locale.ROOT, "bodies=%d updates=%d avg=%.3f ms leaks=%d | %s",
            Bodies.bodies().size(), Bodies.updates, ms, Bodies.leaks, Hooks.report());
    }

    /** Patches that should have run for a body and did not, or "" when all did. */
    public static String silentPatches() {
        return Hooks.silent();
    }
}
