package thosewhoremain;

import java.io.IOException;
import java.lang.ref.WeakReference;
import java.lang.reflect.Field;
import java.lang.reflect.Method;
import java.nio.ByteBuffer;
import java.util.ArrayList;
import java.util.Collection;
import java.util.IdentityHashMap;
import java.util.Iterator;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import zombie.ai.AIBrainPlayerControlVars;
import zombie.AttackType;
import zombie.CombatManager;
import zombie.ai.states.OpenWindowState;
import zombie.ai.states.SwipeStatePlayer;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoLivingCharacter;
import zombie.characters.IsoPlayer;
import zombie.characters.IsoZombie;
import zombie.characters.SurvivorDesc;
import zombie.characters.SurvivorFactory;
import zombie.characters.animals.IsoAnimal;
import zombie.characters.component.AIComponent;
import zombie.characters.component.CharacterInputComponent;
import zombie.core.physics.BallisticsController;
import zombie.core.skinnedmodel.advancedanimation.AdvancedAnimator;
import zombie.core.skinnedmodel.advancedanimation.AnimLayer;
import zombie.core.skinnedmodel.advancedanimation.SubLayerSlot;
import zombie.inventory.InventoryItem;
import zombie.inventory.types.HandWeapon;
import zombie.iso.IsoCamera;
import zombie.iso.IsoCell;
import zombie.iso.IsoGridSquare;
import zombie.iso.IsoMovingObject;
import zombie.iso.IsoWorld;
import zombie.iso.fboRenderChunk.FBORenderCell;
import zombie.iso.fboRenderChunk.FBORenderTracerEffects;
import zombie.iso.objects.IsoWindow;
import zombie.pathfind.PathFindBehavior2;
import zombie.scripting.objects.MoodleType;

/**
 * The NPC bodies: IsoPlayer objects the game updates by itself, plus what keeps them from acting as "the player".
 * Everything runs on the game's main thread, but for roomForPath. Public because the advice of our patches is copied
 * into game classes. Proven in game in our earlier mod (Kin of the Wastes 0.0.45); its lessons are kept as comments.
 *
 * What an IsoPlayer does in its update that an NPC must not (42.23.0, IsoPlayer.updateInternal2):
 *   - makes itself IsoPlayer.instance and the camera character: put back when the update ends (exitUpdate);
 *   - touches per-player things by playerIndex (cursor, reticle): index INSIDE during the update, 0 the rest of the
 *     time, because zombies read the square's light through the target's index and only index 0 is lit;
 *   - reads the keyboard, which goes to every IsoPlayer with index 0: InputHook;
 *   - drives the music by the zombies around it: MusicHook / ThreatHook;
 *   - runs updateLOS, which sets how visible things are for the real player: skipped through the game's own "remote"
 *     check. PZ_Optimization edits updateLOS and its caller, so those two are left alone. The flag is up only from
 *     ThreatHook to BaseUpdateHook.
 * What it does only for a real player and a body needs too: being drawn (RenderHook), being noticed by zombies (Sight).
 */
public final class Bodies {
    /** The fourth split-screen slot: nobody's in single player. */
    static final int INSIDE = 3;
    /** Bytes for the points of one way, 16 each: the game's own 3072 are too few. */
    private static final int PATH_BYTES = 65536;

    private static final Map<IsoPlayer, Npc> BODIES = new IdentityHashMap<>();

    /** The bodies taken away, as long as the memory still holds them: does the game go on with one? */
    private static final List<WeakReference<IsoPlayer>> GONE = new ArrayList<>();

    /** The bodies taken away whose skeleton is still to be given back, and since when (System.nanoTime). */
    static final Map<IsoPlayer, Long> LEAVING = new IdentityHashMap<>();
    /** The last frames with the body are drawn on another thread, so its skeleton goes back only after this. */
    private static final long SKELETON_WAIT = 3_000_000_000L;
    /** Still drawn after so long (its world was closed): forgotten without it. */
    private static final long SKELETON_LOST = 60_000_000_000L;

    static String lastError;
    static long updates;
    /** Main thread time in updating and drawing our bodies. */
    static long nanos;
    /** How often a body was found to be "the player" or in front of the camera outside of its own update: must stay 0. */
    static long leaks;

    private static Field pathBuffer;
    private static boolean pathFailed;
    private static Field[] layerFields;
    private static Method renderPlayer;
    private static boolean renderFailed;
    private static boolean sightFailed;

    private Bodies() {}

    // ----- called by the patches: public, cheap for everyone who is not ours, never throw -----

    public static void enterUpdate(IsoPlayer body) {
        if (BODIES.isEmpty()) return;
        Npc n = BODIES.get(body);
        if (n == null) return;
        Hooks.update++;
        n.savedInstance = IsoPlayer.getInstance();
        n.savedCamera = IsoCamera.getCameraCharacter();
        n.inUpdate = true;
        n.updateStart = System.nanoTime();
        body.playerIndex = INSIDE;
    }

    public static void exitUpdate(IsoPlayer body) {
        if (BODIES.isEmpty()) return;
        Npc n = BODIES.get(body);
        if (n == null || !n.inUpdate) return;
        n.inUpdate = false;
        body.playerIndex = 0;
        body.remote = false;
        IsoPlayer.setInstance(n.savedInstance);
        if (n.savedCamera == null) IsoCamera.clearCameraCharacter();
        else IsoCamera.setCameraCharacter(n.savedCamera);
        n.savedInstance = null;
        n.savedCamera = null;
        try {
            Sight.feed(n, body);
        } catch (Throwable t) {
            Log.error("zombies around a body", t);
        }
        n.updates++;
        updates++;
        nanos += System.nanoTime() - n.updateStart;
    }

    /** The pathfinding thread of a world begins: a bigger buffer for its answers. */
    public static void roomForPath(Object thread) {
        if (pathFailed) return;
        try {
            if (pathBuffer == null) pathBuffer = findPathBuffer();
            ByteBuffer old = (ByteBuffer) pathBuffer.get(thread);
            if (old.capacity() >= PATH_BYTES) return;
            pathBuffer.set(thread, ByteBuffer.allocateDirect(PATH_BYTES).order(old.order()));
            Hooks.path = true;
        } catch (Throwable t) {
            pathFailed = true;
            Log.error("the buffer for long ways stays small", t);
        }
    }

    /** Not public in the game; the offline check looks it up too. */
    public static Field findPathBuffer() throws ReflectiveOperationException {
        Field f = Class.forName("zombie.pathfind.nativeCode.PathfindNativeThread").getDeclaredField("pathBb");
        f.setAccessible(true);
        return f;
    }

    /** Draw our bodies with the game's own method for one player (it checks screen, light and cutaways itself). */
    public static void renderBodies(FBORenderCell renderer, int playerIndex) {
        if (BODIES.isEmpty() || renderFailed) return;
        Hooks.render++;
        long began = System.nanoTime();
        try {
            if (renderPlayer == null) renderPlayer = findRenderPlayer();
            for (Map.Entry<IsoPlayer, Npc> e : BODIES.entrySet()) {
                renderPlayer.invoke(renderer, playerIndex, e.getKey());
                e.getValue().draws++;
            }
        } catch (Throwable t) {
            renderFailed = true;
            Log.error("cannot draw NPCs, they stay invisible", t);
        }
        nanos += System.nanoTime() - began;
    }

    /** Private in the game; the offline check looks it up too. */
    public static Method findRenderPlayer() throws NoSuchMethodException {
        Method m = FBORenderCell.class.getDeclaredMethod("renderPlayer", int.class, IsoPlayer.class);
        m.setAccessible(true);
        return m;
    }

    /** True: skip the method, it is for real players only. */
    public static boolean skipMusic(IsoPlayer body) {
        if (BODIES.isEmpty() || !BODIES.containsKey(body)) return false;
        Hooks.music++;
        return true;
    }

    /** As skipMusic; also asks updateInternal1 to leave updateLOS out. */
    public static boolean skipThreat(IsoPlayer body) {
        if (BODIES.isEmpty()) return false;
        Npc n = BODIES.get(body);
        if (n == null) return false;
        Hooks.threat++;
        if (n.inUpdate) body.remote = true;
        return true;
    }

    /** IsoGameCharacter.update starts: updateLOS is behind us, the body is a normal one again. */
    public static void baseUpdate(IsoGameCharacter character) {
        if (BODIES.isEmpty() || !(character instanceof IsoPlayer body) || !BODIES.containsKey(body)) return;
        Hooks.base++;
        body.remote = false;
    }

    /** Breath is counted as for a player who moves as this body did in the last update; afterwards all is as before. */
    public static void breathBegins(IsoPlayer body) {
        if (BODIES.isEmpty()) return;
        Npc n = BODIES.get(body);
        if (n == null) return;
        Hooks.breath++;
        n.savedSpeed = body.currentSpeed;
        n.savedRunning = body.isRunning();
        n.savedSprinting = body.isSprinting();
        body.currentSpeed = n.moved;
        body.setRunning(n.moved == 1);
        body.setSprinting(n.moved > 1);
    }

    public static void breathEnds(IsoPlayer body) {
        if (BODIES.isEmpty()) return;
        Npc n = BODIES.get(body);
        if (n == null) return;
        body.currentSpeed = n.savedSpeed;
        body.setRunning(n.savedRunning);
        body.setSprinting(n.savedSprinting);
    }

    public static boolean keyboardAllowed(CharacterInputComponent input, boolean allowed) {
        if (!allowed || BODIES.isEmpty()) return allowed;
        IsoPlayer owner = input.tryGetECSOwnerEntityAs(IsoPlayer.class);
        if (owner == null || !BODIES.containsKey(owner)) return true;
        Hooks.input++;
        return false;
    }

    /** As if the key for a blow at the ground were held: FloorKeyHook. */
    public static boolean floorKey(CharacterInputComponent input, boolean down) {
        if (down || BODIES.isEmpty()) return down;
        IsoPlayer owner = input.tryGetECSOwnerEntityAs(IsoPlayer.class);
        Npc n = owner == null ? null : BODIES.get(owner);
        if (n == null || !n.low) return false;
        Hooks.key++;
        return true;
    }

    /** Right before the game copies the NPC's controls into the body: the legs follow the path the game has found. */
    public static void controls(AIComponent ai, IsoPlayer body) {
        if (BODIES.isEmpty()) return;
        Npc n = BODIES.get(body);
        if (n == null) return;
        Hooks.controls++;
        AIBrainPlayerControlVars vars = ai.getHumanControlVars();
        PathFindBehavior2 way = body.getPathFindBehavior2();
        boolean moving = body.hasPath() && way.shouldBeMoving();
        // Told to go elsewhere the game turns the body on the spot first; a player who runs turns in the stride
        if (n.run && n.ran && !moving && body.hasPath() && !way.stopping) moving = true;
        n.ran = n.run && moving;
        if (Fight.controls(n, body, vars)) return;
        vars.justMoved = moving;
        vars.strafeX = 0;
        vars.strafeY = 0;
        vars.running = n.run && moving;
        n.moved = vars.running ? 1 : moving ? 0.5f : 0;
        if (vars.running) gait(n, body, vars);
    }

    /**
     * A zombie goes back to the pool: ReuseHook. One killed by a body is on no list any more when that body is taken away, so
     * Sight.forget misses it; it would come back as another zombie that remembers, and keeps in memory, somebody long gone.
     */
    public static void reused(IsoZombie zombie) {
        if (!(zombie.spottedLast instanceof IsoPlayer who)) return;
        for (IsoPlayer real : IsoPlayer.players) if (real == who) return;    // the game's own business
        zombie.spottedLast = null;
        Hooks.reuse++;
    }

    /** Running or sprinting, as a player with Shift or Alt: the game has cleared both flags earlier in this update. */
    private static void gait(Npc n, IsoPlayer body, AIBrainPlayerControlVars vars) {
        String held = "";
        if (body.getMoodles().getMoodleLevel(MoodleType.ENDURANCE) >= 3) held = "out of breath, I can only walk";
        else if (n.sprint && !body.canSprint()) held = "I cannot sprint, too little breath or something heavy in my hands: I run";
        // A player who sprints through trees falls
        else if (n.sprint && body.isInTrees()) held = "trees: I run and do not sprint";
        if (n.sprint && held.isEmpty()) {
            body.setSprinting(true);
            vars.running = false;
            n.moved = 1.5f;
        }
        if (held.equals(n.gait)) return;
        n.gait = held;
        if (!held.isEmpty()) n.note(held);
    }

    public static boolean targetVisible(IsoZombie zombie, boolean visible) {
        if (BODIES.isEmpty() || !(zombie.getTarget() instanceof IsoPlayer body) || !BODIES.containsKey(body)) return visible;
        Hooks.sight++;
        try {
            return Sight.targetVisible(zombie, body);
        } catch (Throwable t) {   // out of here it would end the game
            if (!sightFailed) Log.error("what a zombie sees of an NPC", t);
            sightFailed = true;
            return visible;
        }
    }

    /** True: ours, this frame of opening a window is done: what OpenWindowState.execute does, less the player's part. */
    public static boolean holdsWindow(IsoGameCharacter owner) {
        Npc n = npcOf(owner);
        if (n == null) return false;
        Hooks.window++;
        try {
            if (!owner.getVariableBoolean("bOpenWindow")) return true;
            IsoWindow window = owner.get(OpenWindowState.WINDOW);
            if (window == null || window.getObjectIndex() == -1) owner.setVariable("bOpenWindow", false);
            else owner.faceThisObject(window);
        } catch (Throwable t) {
            Log.error("no window to open", t);
        }
        return true;
    }

    public static void windowOpened(IsoGameCharacter owner, IsoWindow window) {
        Npc n = npcOf(owner);
        if (n == null) return;
        try {
            if (window == null || window.getObjectIndex() == -1 || window.IsOpen()) return;
            window.ToggleWindow(owner);
            n.note(window.IsOpen() ? "the window opens" : "the window should open, but the game keeps it shut");
        } catch (Throwable t) {
            Log.error("the window did not open", t);
        }
    }

    /** May this blow, or this car, do harm? Only a no between players is looked at again, and only when one is ours. */
    public static boolean mayHurt(IsoMovingObject from, IsoMovingObject to, boolean allowed) {
        if (allowed || BODIES.isEmpty()) return allowed;
        IsoPlayer a = CombatManager.getPVPPlayerFromObject(from), b = CombatManager.getPVPPlayerFromObject(to);
        if (a == null || b == null || a instanceof IsoAnimal || b instanceof IsoAnimal || !isBody(a) && !isBody(b)) return false;
        Hooks.pvp++;
        // Ours let a human get up again (Fight.lua): a blow that was on its way when they fell does nothing either
        if (isBody(a) && Down.posture(b) != Down.STANDS) return false;
        return !b.isGodMod();
    }

    /** In the middle of a blow of one of ours: whom does it meet? */
    public static void blowLands(SwipeStatePlayer swing, IsoGameCharacter by, AttackType type) {
        Npc n = npcOf(by);
        if (n == null) return;
        Hooks.blow++;
        try {
            Fight.lands(n, (IsoPlayer) by, swing, type);
        } catch (Throwable t) {
            Log.error("a blow", t);
        }
    }

    /** Which part of somebody on the ground the blow meets: FloorHook. */
    public static CombatManager.HitData floorHit(IsoLivingCharacter by, HandWeapon weapon, IsoMovingObject target, CombatManager.HitData data) {
        Npc n = npcOf(by);
        if (n == null || data == null || weapon == null || weapon.isRanged() || !by.isAimAtFloor()
            || !(target instanceof IsoGameCharacter foe) || !foe.isProne()) return data;
        Hooks.floor++;
        try {
            return Down.meets(n, (IsoPlayer) by, weapon, foe, data);
        } catch (Throwable t) {
            Log.error("a blow at the ground", t);
            return data;
        }
    }

    public static void swingHeard(IsoGameCharacter by, String sound) {
        if (npcOf(by) == null) return;
        Hooks.swing++;
        try {
            Fight.heard((IsoPlayer) by, sound);
        } catch (Throwable t) {
            Log.error("the sound of a blow", t);
        }
    }

    /** With a gun raised: AimHook. The body was turned to its foe in Fight.controls and stays like that, the barrel level. */
    public static boolean aimsItself(IsoPlayer body) {
        if (npcOf(body) == null) return false;
        Hooks.aim++;
        body.setTargetVerticalAimAngle(0);
        return true;
    }

    public static void aimed(BallisticsController barrel) {
        if (BODIES.isEmpty()) return;
        for (Map.Entry<IsoPlayer, Npc> e : BODIES.entrySet()) {
            if (e.getKey().getBallisticsController() != barrel) continue;
            try {
                Shot.aim(e.getValue(), e.getKey(), barrel);
            } catch (Throwable t) {
                Log.error("taking aim", t);
            }
            return;
        }
    }

    /** ChanceHook: only number 0 is lit. */
    public static void chanceBegins(IsoGameCharacter by) {
        Npc n = npcOf(by);
        if (n == null || n.savedIndex >= 0) return;
        Hooks.chance++;
        n.savedIndex = ((IsoPlayer) by).playerIndex;
        ((IsoPlayer) by).playerIndex = 0;
    }

    public static void chanceEnds(IsoGameCharacter by) {
        Npc n = npcOf(by);
        if (n == null || n.savedIndex < 0) return;
        ((IsoPlayer) by).playerIndex = n.savedIndex;
        n.savedIndex = -1;
    }

    private static Npc npcOf(IsoGameCharacter character) {
        return BODIES.isEmpty() || !(character instanceof IsoPlayer body) ? null : BODIES.get(body);
    }

    // ----- called from Lua through RemainNative -----

    /** Outside of any update: nobody of ours may be taken for the player or be followed by the camera. */
    static void checkPlayer() {
        if (!LEAVING.isEmpty()) returnSkeletons(System.nanoTime());
        if (BODIES.isEmpty()) return;
        if (isBody(IsoPlayer.getInstance()) || npcOf(IsoCamera.getCameraCharacter()) != null) leaks++;
        for (IsoPlayer p : IsoPlayer.players) if (isBody(p)) leaks++;
        // Taken away by the game: sweep comes once a second, a bite may come sooner
        for (IsoPlayer body : BODIES.keySet()) if (body.getCurrentSquare() == null && !body.isDead()) Sight.forget(body);
    }

    static IsoPlayer spawn(int x, int y, int z, boolean female) {
        lastError = null;
        if (zombie.network.GameClient.client || zombie.network.GameServer.server) return fail("single player only");
        IsoCell cell = IsoWorld.instance.currentCell;
        IsoGridSquare square = cell == null ? null : cell.getGridSquare(x, y, z);
        if (square == null) return fail("that square is not loaded");
        if (!square.isFree(false)) return fail("that square is occupied");
        SurvivorDesc desc = SurvivorFactory.CreateSurvivor(SurvivorFactory.SurvivorType.Neutral, female);
        Look.voice(desc, female);   // before the body: its constructor reads the voice
        IsoPlayer body = new IsoPlayer(cell, desc, x, y, z);   // the constructor puts it on the cell's object list
        BODIES.put(body, new Npc());
        body.setNpc(true);
        body.playerIndex = 0;
        // With -debug the option Cheat.Player.StartInvisible makes every new IsoPlayer unseen by zombies and immortal
        body.setGhostMode(false);
        body.setGodMod(false);
        body.setCurrentSquareFromPosition();
        body.setSceneCulled(false);
        return body;
    }

    private static IsoPlayer fail(String why) {
        lastError = why;
        return null;
    }

    /** The body as the game itself would write a player: things, wounds, skills, needs, looks, voice, place. */
    static Packed pack(IsoPlayer body) throws IOException {
        return new Packed(Store.bytes(buffer -> body.save(buffer, false)), IsoWorld.getWorldVersion());
    }

    /** A packed body back in the world, on that spot, made the way the game makes the player of a loaded save. */
    static IsoPlayer unpack(Packed packed, float x, float y, float z) throws IOException {
        lastError = null;
        if (zombie.network.GameClient.client || zombie.network.GameServer.server) return fail("single player only");
        IsoCell cell = IsoWorld.instance.currentCell;
        if (cell == null || cell.getGridSquare((int) Math.floor(x), (int) Math.floor(y), (int) Math.floor(z)) == null) {
            return fail("that square is not loaded");
        }
        IsoPlayer before = IsoPlayer.getInstance();
        // This constructor makes a body at 0,0,0, and such a one it does not put on the cell's object list. For the
        // player IsoWorld.init does that after loading; without it the body is never updated nor drawn (Kin 0.0.21)
        IsoPlayer body = new IsoPlayer(cell);
        BODIES.put(body, new Npc());
        boolean done = false;
        try {
            body.setNpc(true);
            body.playerIndex = INSIDE;     // see equip
            IsoPlayer.setInstance(body);   // the game loads a player as "the player", and saves it so too
            ByteBuffer in = ByteBuffer.wrap(packed.bytes);
            body.load(in, packed.world, false);
            body.playerIndex = 0;
            if (in.hasRemaining()) Log.warn("a body left " + in.remaining() + " of " + packed.bytes.length + " bytes unread");
            body.setPosition(x, y, z);
            body.setNextX(x);
            body.setNextY(y);
            body.setLastX(x);
            body.setLastY(y);
            body.setLastZ(z);
            body.setGhostMode(false);
            body.setGodMod(false);
            body.setAsleep(false);         // nothing but the flag is saved of its sleep
            body.setSneaking(false);
            body.setCurrentSquareFromPosition();
            body.setMovingSquareNow();
            cell.addMovingObject(body);
            if (!inWorld(cell, body)) return fail("the world did not take the body");
            body.getInventory().addItemsToProcessItems();
            body.setSceneCulled(false);
            body.resetModelNextFrame();
            done = true;
            return body;
        } finally {
            IsoPlayer.setInstance(before);
            if (!done) despawn(body);
        }
    }

    /**
     * The game tells its Lua of it by the number of the player. Outside of an update a body has the player's own: its knife
     * would end the player's fishing (FishingHandler.lua).
     */
    static void equip(IsoPlayer body, InventoryItem item, boolean both) {
        int index = body.playerIndex;
        body.playerIndex = INSIDE;
        try {
            InventoryItem before = body.getPrimaryHandItem(), other = body.getSecondaryHandItem();
            // What was held with both hands leaves both: ISEquipWeaponAction.complete
            if (other != null && (both || other == before || other == item)) body.setSecondaryHandItem(null);
            if (before != null && before != item) body.setPrimaryHandItem(null);
            body.setPrimaryHandItem(item);
            if (both) body.setSecondaryHandItem(item);
        } finally {
            body.playerIndex = index;
        }
    }

    /** A weapon that breaks may put its handle into the hand: the same number as in equip. */
    static void wear(IsoPlayer body, int condition) {
        InventoryItem item = body.getPrimaryHandItem();
        if (item == null) return;
        int index = body.playerIndex;
        body.playerIndex = INSIDE;
        try {
            item.setCondition(condition);
        } finally {
            body.playerIndex = index;
        }
    }

    static void despawn(IsoPlayer body) {
        if (BODIES.remove(body) == null) return;
        body.getInventory().removeItemsFromProcessItems();
        emptyHands(body);
        body.setSceneCulled(true);
        BallisticsController barrel = body.getBallisticsController();
        body.removeFromWorld();
        // It goes back to the pool and still knows whose it was
        if (barrel != null && body.getBallisticsController() == null) barrel.setIsoGameCharacter(null);
        body.removeFromSquare();
        Sight.forget(body);
        letGo(body);
    }

    /**
     * The game never takes a player out of these lists, it does so only for its zombies: with all it carries the body would
     * stay in the memory for ever (seen in game, 0.0.4 to 0.0.6: 16 of 16; tools/HeapWho.java names who holds them). Its
     * last sounds are still played, from another list. What is left are a few scratch lists the game writes over by itself.
     */
    private static void letGo(IsoPlayer body) {
        body.getEmitter().unregister();
        FBORenderTracerEffects.getInstance().releaseWeaponTransform(body);
        // A loaded body stands there under two numbers: its constructor's and the saved one
        SurvivorDesc desc = body.getDescriptor();
        IsoWorld.instance.survivorDescriptors.values().removeIf(d -> d == desc);
        IsoGameCharacter.getSurvivorMap().values().removeIf(d -> d == desc);
        for (Npc other : BODIES.values()) if (other.foe == body) Fight.stance(other, null);
        for (IsoPlayer other : BODIES.keySet()) if (other.getAttackedBy() == body) other.setAttackedBy(null);
        for (IsoPlayer other : IsoPlayer.players) if (other != null && other.getAttackedBy() == body) other.setAttackedBy(null);
        LEAVING.put(body, System.nanoTime());
        GONE.add(new WeakReference<>(body));
    }

    /** What a body holds is on the game's list of working things until it is put down; no event for Lua, unlike equip. */
    private static void emptyHands(IsoPlayer body) {
        InventoryItem first = body.getPrimaryHandItem(), second = body.getSecondaryHandItem();
        if (first != null) first.setEquipParent(null);
        if (second != null && second != first) second.setEquipParent(null);
    }

    /** The game lends every character a skeleton and takes it back from zombies only (IsoZombie.resetForReuse). */
    static int returnSkeletons(long now) {
        int given = 0;
        for (Iterator<Map.Entry<IsoPlayer, Long>> it = LEAVING.entrySet().iterator(); it.hasNext(); ) {
            Map.Entry<IsoPlayer, Long> e = it.next();
            long waited = now - e.getValue();
            IsoPlayer body = e.getKey();   // the entry is no good after remove()
            boolean drawn = body.hasActiveModel();
            if (waited < SKELETON_WAIT || drawn && waited < SKELETON_LOST) continue;
            it.remove();
            if (drawn) continue;
            try {
                AdvancedAnimator animator = body.getAdvancedAnimator();
                animator.reset();   // first, as in IsoPlayer.Reset
                body.releaseAnimationPlayer();
                releaseLayers(animator);
                given++;
            } catch (Throwable t) {
                Log.error("the skeleton of a removed body", t);
            }
        }
        return given;
    }

    /**
     * The layers of its animation are lent too, and every layer names the body. The game takes them back from nobody: it
     * uses its zombies again, layers and all. The animator must forget them, they will be another character's.
     */
    @SuppressWarnings("unchecked")
    static void releaseLayers(AdvancedAnimator animator) throws ReflectiveOperationException {
        if (layerFields == null) layerFields = findLayers();
        AnimLayer root = (AnimLayer) layerFields[0].get(animator);
        List<SubLayerSlot> all = (List<SubLayerSlot>) layerFields[1].get(animator);
        List<SubLayerSlot> above = new ArrayList<>(all);
        all.clear();
        layerFields[0].set(animator, null);
        for (SubLayerSlot slot : above) slot.release();   // with the layer in it
        if (root != null) root.release();
    }

    /** Private in the game; the offline check looks them up too. */
    public static Field[] findLayers() throws NoSuchFieldException {
        Field root = AdvancedAnimator.class.getDeclaredField("rootLayer"), above = AdvancedAnimator.class.getDeclaredField("subLayers");
        root.setAccessible(true);
        above.setAccessible(true);
        return new Field[] { root, above };
    }

    /** The memory gives up what nobody holds any more; not on this thread, it takes a moment. */
    static void collect() {
        Thread t = new Thread(System::gc, "TWR collect");
        t.setDaemon(true);
        t.start();
    }

    /** Removed bodies somebody still holds. */
    static int kept() {
        GONE.removeIf(r -> r.get() == null);
        return GONE.size();
    }

    /** What stands around the player, and whether anything is left of the bodies taken away: for the measurement. */
    static String scene() {
        IsoCell cell = IsoWorld.instance.currentCell;
        IsoPlayer player = IsoPlayer.players[0];
        if (cell == null || player == null) return "no world";
        int near = 0, after = 0, drawn = 0;
        for (IsoZombie z : cell.getZombieList()) {
            if (z.hasActiveModel()) drawn++;
            if (z.getTarget() != null) after++;
            if (Math.hypot(z.getX() - player.getX(), z.getY() - player.getY()) < 20) near++;
        }
        int left = 0;
        StringBuilder who = new StringBuilder();
        GONE.removeIf(r -> r.get() == null);
        for (WeakReference<IsoPlayer> r : GONE) {
            IsoPlayer body = r.get();
            if (body == null) continue;
            boolean model = body.hasActiveModel(), world = inWorld(cell, body);
            if (!model && !world) continue;
            left++;
            SurvivorDesc desc = body.getDescriptor();
            if (left <= 3) who.append(left == 1 ? " (" : ", ").append(desc == null ? "?" : desc.getForename() + " " + desc.getSurname())
                .append(model ? ", drawn" : "").append(world ? ", updated" : "").append(body.isDead() ? ", dead" : "");
        }
        Runtime vm = Runtime.getRuntime();
        return String.format(Locale.ROOT,
            "player at %.0f,%.0f; zombies %d, within 20 tiles %d, with a model %d, after somebody %d; objects %d; removed bodies still at work %d%s, in memory %d; memory %d MB",
            player.getX(), player.getY(), cell.getZombieList().size(), near, drawn, after, cell.getObjectList().size(), left, left > 0 ? who + ")" : "", GONE.size(),
            (vm.totalMemory() - vm.freeMemory()) >> 20);
    }

    /** On the lists of what the game updates, now or from the next tick on. */
    private static boolean inWorld(IsoCell cell, IsoPlayer body) {
        return cell != null && (cell.getObjectList().contains(body) || cell.getAddList().contains(body));
    }

    /** Forget bodies the game itself took out of the world (a corpse now, or an unloaded chunk). */
    static int sweep() {
        if (BODIES.isEmpty()) return 0;
        IsoCell cell = IsoWorld.instance.currentCell;
        int gone = 0;
        for (Iterator<IsoPlayer> it = BODIES.keySet().iterator(); it.hasNext(); ) {
            IsoPlayer body = it.next();
            if (inWorld(cell, body)) continue;
            it.remove();
            if (!body.isDead()) {   // the dead are the game's own business: zombies eat them
                body.getInventory().removeItemsFromProcessItems();
                emptyHands(body);
                Sight.forget(body);
            }
            // Nobody else does it: its model would be kept, and with it the body, until the game is left. The corpse has its own
            body.setSceneCulled(true);
            letGo(body);
            gone++;
        }
        return gone;
    }

    static void reset() {
        for (IsoPlayer body : BODIES.keySet()) letGo(body);
        BODIES.clear();
        GONE.clear();
        Watch.reset();
        leaks = 0;
    }

    static Collection<IsoPlayer> bodies() {
        return BODIES.keySet();
    }

    static Npc npc(IsoPlayer body) {
        return body == null ? null : BODIES.get(body);
    }

    static boolean isBody(IsoPlayer body) {
        return body != null && BODIES.containsKey(body);
    }

    /** "sneak", "walk", "run" or "sprint"; the last two as far as a player could. */
    static void pace(IsoPlayer body, String pace) {
        Npc n = BODIES.get(body);
        if (n == null) return;
        n.run = "run".equals(pace) || "sprint".equals(pace);
        n.sprint = "sprint".equals(pace);
        n.gait = "";
        body.setSneaking("sneak".equals(pace));
        body.setPathfindRunning(n.run);
    }

    /** Everything that decides whether the body can be seen and hurt, in one line. */
    static String describe(IsoPlayer body) {
        Npc n = BODIES.get(body);
        if (n == null) return "not ours";
        return String.format(Locale.ROOT,
            "updated=%d drawn=%d onScreen=%b alpha=%.2f->%.2f model=%b culled=%b square=%b invisible=%b god=%b breath=%.2f",
            n.updates, n.draws, body.isOnScreen(), body.getAlpha(0), body.getTargetAlpha(0), body.hasActiveModel(),
            body.isSceneCulled(), body.getCurrentSquare() != null, body.isInvisible(), body.isGodMod(),
            body.getStats().get(zombie.characters.CharacterStat.ENDURANCE));
    }
}
