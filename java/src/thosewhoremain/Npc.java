package thosewhoremain;

import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.IdentityHashMap;
import java.util.List;
import java.util.Map;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoPlayer;
import zombie.characters.IsoZombie;
import zombie.core.skinnedmodel.animation.AnimationTrack;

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
    /** Steps in the stance, seen towards the foe: 1 closer, -1 back; and to one side or the other. */
    float ahead;
    float side;
    /** Strike as soon as possible, until this time (System.nanoTime); 0: no wish to. */
    long wish;
    boolean shove;
    /** Of one on the ground: its hips, not its head. */
    boolean hips;
    /** The blow that has begun is meant for a zombie on the ground. */
    boolean low;
    /** The blow that has begun is one at a human: the weapon goes up slower, for so many seconds by now. See Raise. */
    boolean raises;
    float raised;
    /** Animations that run slower for that, and their own speed. */
    final Map<AnimationTrack, Float> slowed = new IdentityHashMap<>();
    /** Where it looked when that blow began: it does not follow a foe who steps aside. */
    float swingX;
    float swingY;
    /** Hit while the weapon went up: this blow does nothing any more. */
    boolean broken;
    /** The last blow was broken off: the next one is not, or whoever strikes first and fast enough is never struck. */
    boolean stubborn;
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
    boolean savedRunning;
    boolean savedSprinting;

    /** Zombies whose target is this body: Sight.look. */
    int chasers;
    /** Zombies between which and the body nothing blocks the sight; looked up again at this time. */
    final List<IsoZombie> inView = new ArrayList<>();
    long nextView;
    /** What was noted about each zombie, so that only changes are written down. */
    final Map<IsoZombie, Changes> known = new IdentityHashMap<>();

    /** Lines for the journal, fetched by Lua. */
    final ArrayDeque<String> notes = new ArrayDeque<>();

    void note(String line) {
        if (notes.size() >= MAX_NOTES) notes.removeFirst();
        notes.addLast(line);
    }
}
