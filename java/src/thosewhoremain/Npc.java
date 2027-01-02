package thosewhoremain;

import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.IdentityHashMap;
import java.util.List;
import java.util.Map;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoPlayer;
import zombie.characters.IsoZombie;

/** What Bodies and Sight remember about one body. What it wants and knows will be the brain's, not here. */
final class Npc {
    private static final int MAX_NOTES = 300;

    boolean run;
    /** Sprint while running, as far as the game lets a player: Bodies.gait. */
    boolean sprint;
    /** It ran in the last update: it turns in its stride. */
    boolean ran;
    /** How fast it moved in the last update, as IsoPlayer.currentSpeed counts it: 0, 0.5 a walk, 1 a run, 1.5 a sprint. */
    float moved;
    /** Why it does not run or sprint although it should, "" when it does: said once. */
    String gait = "";

    /** In the fighting stance against this one: Fight. Null: it goes about as usual. */
    IsoGameCharacter foe;
    /** The weapon raised without a foe, looking at this point: Fight.guard. */
    boolean guards;
    float gazeX, gazeY;
    /** ... and on its way like that, from the middle of one square to the next, the goal the last; null: it stands. */
    List<float[]> way;
    int wayX, wayY, wayZ;
    /** Steps in the stance, seen towards the foe: 1 closer, -1 back; and to one side or the other. */
    float ahead;
    float side;
    /** Strike as soon as possible, until this time (System.nanoTime); 0: no wish to. */
    long wish;
    /** Since when it has wanted to strike and has not, 0: it does not want to; what kept it from it, in updates: for the journal. */
    long wants;
    long wantedAt;
    int sideways, tooFar, unready;
    boolean shove;
    /** The next shot is for the head: Shot. */
    boolean head;
    /** Its foe and those next to the line of fire have been in the physics for so many updates, since then: Shot.track. */
    int tracked;
    long trackedSince;
    /** Of one on the ground: its hips, not its head. */
    boolean hips;
    /** Walk up to one on the ground like anybody, the weapon down, as near as this; 0: in the stance. walks: not there yet. */
    float beside;
    boolean walks;
    /** The blow is to land when the foe is this near: Fight.comes. 0: at once. */
    float reach;
    /** How far the foe was in the last update, when that was, and how fast it has been coming nearer, tiles a second. */
    float far = -1;
    long farAt;
    float closing;
    /** The blow that has begun is meant for somebody on the ground. */
    boolean low;
    /** What the last blow at one on the ground met, "" for one at somebody on their feet. */
    String met = "";
    int strikes;
    long struck;
    /** A blow has begun and not yet come to where it lands. */
    boolean swings;
    /** So many came there, whether they met somebody or not. */
    int landed;

    long updates;
    long draws;

    // Kept from the beginning of an update to its end
    boolean inUpdate;
    long updateStart;
    IsoPlayer savedInstance;
    IsoGameCharacter savedCamera;
    float savedSpeed;
    /** ChanceHook; -1: not under way. */
    int savedIndex = -1;
    boolean savedRunning;
    boolean savedSprinting;

    /** Zombies whose target is this body: Sight.look. */
    int chasers;
    /** Zombies between which and the body nothing blocks the sight; looked up again at this time. */
    final List<IsoZombie> inView = new ArrayList<>();
    long nextView;
    /** ... by the clock on the wall. */
    long viewedAt;
    /** How wide it sees at the moment, as a cosine, and the game's two eased values behind that: Sight.cone. */
    double cone = 1;
    float luma;
    float width = 180;
    /** What was noted about each zombie, so that only changes are written down. */
    final Map<IsoZombie, Changes> known = new IdentityHashMap<>();

    /** What it has seen of the house it goes through; null: it goes through none. */
    Survey survey;

    /** Lines for the journal, fetched by Lua. */
    final ArrayDeque<String> notes = new ArrayDeque<>();

    void note(String line) {
        if (notes.size() >= MAX_NOTES) notes.removeFirst();
        notes.addLast(line);
    }
}
