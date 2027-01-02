package thosewhoremain;

import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import zombie.AttackType;
import zombie.CombatManager;
import zombie.ai.AIBrainPlayerControlVars;
import zombie.ai.states.PlayerHitReactionState;
import zombie.ai.states.SwipeStatePlayer;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoPlayer;
import zombie.characters.IsoZombie;
import zombie.core.skinnedmodel.animation.AnimationPlayer;
import zombie.inventory.InventoryItem;
import zombie.inventory.types.HandWeapon;
import zombie.iso.IsoGridSquare;
import zombie.iso.Vector2;
import zombie.iso.Vector3;
import zombie.pathfind.PolygonalMap2;
import zombie.scripting.objects.ItemTag;

/**
 * The fighting stance of a body: what a player does with the right mouse button held. It looks at its foe, steps in any
 * direction without turning away, and strikes. When to do what is decided in Lua (Fight.lua), a few times a second; here
 * it is carried out in every update. The blow itself, whom it hits and what it does to them is the game's: AttemptAttack,
 * under the conditions the game sets the player in IsoPlayer.updateInternal2, where this branch is closed to an NPC; and
 * CombatManager.attackCollisionCheck when the weapon is there, which the game asks for a real player only. With a gun in
 * the hands the blow is a shot: Shot.
 */
final class Fight {
    /**
     * While its animation is one of these a body can neither aim nor step nor strike: how the game's names for them begin.
     * Not so REELING, the answer to a blow by a human: there the game lets a player go on with all three (0.1.0 did not and
     * its NPCs stood still under the blows).
     */
    private static final List<String> HELPLESS = List.of("hitreaction", "knockeddown", "onground", "getup", "fall", "bumped",
        "collide", "death", "climb");
    private static final String REELING = "hitreactionpvp";
    /** A wish to strike is forgotten after this: the foe has moved on. */
    private static final long WISH = 300_000_000L;
    /** One that waits for the foe to come is renewed with every thought of Fight.lua: no blow after it has thought better of it. */
    private static final long AWAITED = 130_000_000L;
    /** Facing the foe well enough to strike, and to shoot: the cosine. */
    private static final float FACING = 0.85f, POINTING = 0.97f;
    /**
     * Seconds from the beginning of a blow to where it lands, by the kind of weapon: learned from every blow that lands. A
     * nightstick takes 0.13, a wood axe 0.5 and more (seen in 0.3.1). Until one is known: LANDS.
     */
    private static final Map<String, Float> LANDING = new HashMap<>();
    private static final float LANDS = 0.15f, LONGEST = 0.7f;
    /** No blow at one that is further out of reach than this, however fast it comes: it may stop. */
    private static final float AHEAD = 1.8f;
    /** The game was told to strike and has not begun after this: something came in between. */
    private static final long STUCK = 1_500_000_000L;
    private static final long LONG_WISH = 3_000_000_000L, BREAK = 1_000_000_000L;

    /** The game's own mark that a blow has been heard. */
    private static final String HEARD = "PlayedSwingSound";

    static final Vector2 STEP = new Vector2();

    private Fight() {}

    static void stance(Npc n, IsoGameCharacter foe) {
        if (n.foe != foe) {
            n.tracked = 0;
            n.far = -1;
            n.closing = 0;
            n.wants = 0;
        }
        n.beside = 0;
        n.walks = false;
        ease(n);
        n.foe = foe;
        n.ahead = 0;
        n.side = 0;
        n.wish = 0;
        n.hips = false;
    }

    /** reach: not before the foe will be this near when the blow lands; 0: at once. */
    static void wish(Npc n, boolean shove, double reach) {
        n.wish = Clock.nanos() + (reach > 0 ? AWAITED : WISH);
        n.shove = shove;
        n.reach = (float) reach;
    }

    /**
     * To one on the ground at an ordinary walk with the weapon down, until its head (or hips) is this near; 0: in the stance
     * again. True while there is some way to go.
     */
    static boolean walkUp(Npc n, IsoPlayer body, double near) {
        n.beside = (float) near;
        Vector3 at = near <= 0 || n.foe == null ? null : Down.aim(n.foe, n.hips);
        if (at == null) return n.walks = false;
        double far = Math.hypot(at.x - body.getX(), at.y - body.getY());
        if (far > near + 0.3) n.walks = true;
        else if (far <= near) n.walks = false;
        return n.walks;
    }

    /** Eased a little, for the game moves its people in jerks. */
    private static void measure(Npc n, float far) {
        long now = Clock.nanos();
        float passed = (now - n.farAt) / 1e9f;
        if (n.far < 0 || passed > 0.3f) n.closing = 0;
        else if (passed > 0.001f) n.closing += ((n.far - far) / passed - n.closing) * Math.min(1, passed / 0.08f);
        else return;
        n.far = far;
        n.farAt = now;
    }

    /** Is it time to strike at one that comes running? The weapon needs a moment to get there. */
    private static boolean comes(Npc n, IsoPlayer body, float far) {
        if (n.reach <= 0) return true;
        InventoryItem held = body.getPrimaryHandItem();
        float lands = n.shove || held == null ? LANDS : LANDING.getOrDefault(held.getType(), LANDS);
        return far - Math.min(AHEAD, Math.max(0, Math.min(6, n.closing)) * lands) <= n.reach;
    }

    private static void learn(Npc n, HandWeapon weapon) {
        float took = (Clock.nanos() - n.struck) / 1e9f;
        if (Clock.times() > 1 || took <= 0 || took > LONGEST) return;
        LANDING.merge(weapon.getType(), took, (old, now) -> old + (now - old) * 0.3f);
    }

    /** Why does nothing come of a wish to strike? Said once, when that has gone on for some time. */
    private static void held(Npc n, IsoPlayer body, boolean faces, float far) {
        long now = Clock.nanos();
        boolean anew = now - n.wantedAt > BREAK;    // it has done something else in between
        n.wantedAt = now;
        if (n.wants == 0 || anew && n.wants > 0) {
            n.wants = now;
            n.sideways = n.tooFar = n.unready = 0;
        }
        if (!faces) n.sideways++;
        else if (!comes(n, body, far)) n.tooFar++;
        else n.unready++;
        if (n.wants < 0 || now - n.wants < LONG_WISH) return;
        n.note(String.format(Locale.ROOT, "I have wanted to strike for %.0f s: not turned to it %d updates, too far %d, arms not ready %d; it is at %.2f tiles, I strike from %.2f",
            LONG_WISH / 1e9, n.sideways, n.tooFar, n.unready, far, n.reach));
        n.wants = -1;
    }

    /** One update. True: in the stance, and the controls are filled in. Must run while the game takes the body for number INSIDE. */
    static boolean controls(Npc n, IsoPlayer body, AIBrainPlayerControlVars vars) {
        // The game copies this into the body right after: a blow that has just been struck would be taken back
        vars.initiateAttack = body.isInitiateAttack();
        vars.aiming = false;
        int tracked = n.tracked;
        n.tracked = 0;
        freeStuck(n, body, vars);
        if (n.swings && !striking(body)) {
            n.swings = false;
            n.low = false;
            n.note(String.format(Locale.ROOT, "blow %d was cut short", n.strikes));
        }
        IsoGameCharacter foe = n.foe;
        if (body.hasPath()) return false;
        if (foe == null) return n.guards && watchful(n, body, vars);
        if (foe.isDead() || foe.getCurrentSquare() == null) {
            stance(n, null);
            return false;
        }
        AnimationPlayer bones = body.getAnimationPlayer();
        if (helpless(body) || bones == null || !bones.isReady()) return false;
        Vector3 low = Down.aim(foe, n.hips);
        float dx = (low == null ? foe.getX() : low.x) - body.getX(), dy = (low == null ? foe.getY() : low.y) - body.getY();
        float far = (float) Math.hypot(dx, dy);
        if (low != null && far < 0.05f) {
            dx = body.getForwardDirectionX();    // right over it: there is no better way to look
            dy = body.getForwardDirectionY();
        } else {
            if (far < 0.01f) return false;
            dx /= far;
            dy /= far;
        }
        if (low != null && n.beside > 0 && !striking(body)) {
            if (far <= n.beside) n.walks = false;
            // Not there yet, or it has not yet come to lie: as a player who has let go of the right mouse button
            if (n.walks || Down.posture(foe) == Down.FALLS) {
                body.setForwardDirection(dx, dy);
                vars.running = false;
                vars.strafeX = 0;
                vars.strafeY = 0;
                vars.justMoved = n.walks;
                n.moved = n.walks ? 0.5f : 0;
                n.wish = 0;
                return true;
            }
        }
        measure(n, far);
        vars.aiming = true;
        vars.running = false;
        n.tracked = tracked;
        Shot.track(n, body);
        body.setForwardDirection(dx, dy);
        turned(dx, dy, bones);
        boolean faces = STEP.y >= (!n.shove && Shot.gun(body) != null ? POINTING : FACING);
        float mx = dx * n.ahead - dy * n.side, my = dy * n.ahead + dx * n.side;
        step(n, vars, mx, my, bones);
        if (n.wish != 0) {
            if (Clock.nanos() > n.wish || !(foe instanceof IsoZombie) && Down.posture(foe) != Down.STANDS) n.wish = 0;
            else if (faces && comes(n, body, far) && ready(body) && (n.shove || Shot.gun(body) == null || Shot.tracks(n))) strike(n, body, vars, far);
            else held(n, body, faces, far);
        }
        return true;
    }

    // ----- the weapon raised and nobody to fight: through a house that may not be empty -----

    /** Near enough to the middle of a square on the way, and of the last one. */
    private static final float PASSED = 0.35f, ARRIVED = 0.3f;
    /** It looks so many squares ahead. */
    private static final int AHEAD_SQUARES = 3;

    /** Stand like that and look there. */
    static void guard(Npc n, float x, float y) {
        if (n.foe != null) return;
        n.guards = true;
        n.way = null;
        n.gazeX = x;
        n.gazeY = y;
    }

    static void ease(Npc n) {
        n.guards = false;
        n.way = null;
    }

    /** To this square: "on" its way, "there", or "none": not like this (stairs, a shut door, too far). */
    static String creep(Npc n, IsoPlayer body, int x, int y, int z) {
        IsoGridSquare here = body.getCurrentSquare();
        if (here == null || n.foe != null || n.survey == null || here.getZ() != z) return "none";
        if (Math.hypot(x + 0.5 - body.getX(), y + 0.5 - body.getY()) <= ARRIVED) {
            if (!n.guards) guard(n, body.getX() + body.getForwardDirectionX(), body.getY() + body.getForwardDirectionY());
            n.way = null;
            return "there";
        }
        if (n.way == null || n.wayX != x || n.wayY != y || n.wayZ != z) {
            List<float[]> way = n.survey.way(here, x, y, z);
            if (way == null) return "none";
            n.guards = true;
            n.way = way;
            n.wayX = x;
            n.wayY = y;
            n.wayZ = z;
        }
        return "on";
    }

    private static boolean watchful(Npc n, IsoPlayer body, AIBrainPlayerControlVars vars) {
        AnimationPlayer bones = body.getAnimationPlayer();
        if (helpless(body) || bones == null || !bones.isReady()) return false;
        float mx = 0, my = 0;
        while (n.way != null && !n.way.isEmpty()) {
            float[] to = n.way.getFirst();
            mx = to[0] - body.getX();
            my = to[1] - body.getY();
            if (Math.hypot(mx, my) > (n.way.size() == 1 ? ARRIVED * 0.8f : PASSED)) break;
            n.way.removeFirst();
            mx = my = 0;
        }
        if (n.way != null && !n.way.isEmpty()) {
            float[] there = n.way.get(Math.min(AHEAD_SQUARES, n.way.size()) - 1);
            // Right before the last one it goes on looking the way it came
            if (Math.hypot(there[0] - body.getX(), there[1] - body.getY()) > 0.8) {
                n.gazeX = there[0] + (there[0] - body.getX()) * 2;
                n.gazeY = there[1] + (there[1] - body.getY()) * 2;
            }
        }
        float dx = n.gazeX - body.getX(), dy = n.gazeY - body.getY(), far = (float) Math.hypot(dx, dy);
        if (far > 0.1f) body.setForwardDirection(dx / far, dy / far);
        vars.aiming = true;
        vars.running = false;
        step(n, vars, mx, my, bones);
        return true;
    }

    /** In the stance it steps into this direction of the world; 0, 0: it stands. */
    private static void step(Npc n, AIBrainPlayerControlVars vars, float x, float y, AnimationPlayer bones) {
        boolean steps = x != 0 || y != 0;
        if (steps) turned(x, y, bones);
        vars.strafeX = steps ? STEP.x : 0;
        vars.strafeY = steps ? STEP.y : 0;
        vars.justMoved = steps;
        n.moved = steps ? 0.5f : 0;
    }

    /** A direction in the world as the game's animations want it, x to the right and y ahead: IsoPlayer.updateMovementFromInput. */
    static void turned(float x, float y, AnimationPlayer bones) {
        STEP.set(x, -y);
        STEP.normalize();
        STEP.rotate(bones.getRenderedAngle());
    }

    private static boolean helpless(IsoPlayer body) {
        String state = body.getCurrentActionContextStateName();
        if (state != null && !state.equals(REELING)) for (String begin : HELPLESS) if (state.startsWith(begin)) return true;
        return body.isKnockedDown() || body.isOnFloor() || body.isCurrentState(PlayerHitReactionState.instance());
    }

    /** What the game asks of a player who presses the button. */
    private static boolean ready(IsoPlayer body) {
        return !body.isAttackStarted() && body.getRecoilDelay() <= 0 && body.getMeleeDelay() <= 0 && body.CanAttack();
    }

    private static void strike(Npc n, IsoPlayer body, AIBrainPlayerControlVars vars, float far) {
        n.wish = 0;
        if (n.shove) body.setDoShove(true);
        n.low = Down.posture(n.foe) == Down.LIES;
        body.clearVariable(HEARD);
        HandWeapon gun = n.shove ? null : Shot.gun(body);
        double chance = gun == null ? 0 : Shot.chance(body, n.foe);
        if (gun != null) Shot.choose(n, body);
        body.AttemptAttack(0);
        vars.initiateAttack = body.isInitiateAttack();
        if (!body.isAttackStarted()) {
            body.setDoShove(false);
            n.low = false;
            n.note("I wanted to strike and the game did not let me");
            return;
        }
        n.strikes++;
        n.wants = 0;
        n.swings = true;
        // SwipeStatePlayer.enter plays these for a real player only
        if (body.isDoShove()) body.playSound(body.isAimAtFloor() ? "AttackStomp" : "AttackShove");
        n.struck = Clock.nanos();
        if (gun != null && !body.isDoShove()) {
            n.note(String.format(Locale.ROOT, "shot %d at %.1f tiles with %s, %.0f of 100, at the %s", n.strikes, far, gun.getType(), chance,
                n.head ? "head" : "chest"));
            return;
        }
        InventoryItem held = body.getPrimaryHandItem();
        n.note(String.format(Locale.ROOT, "strike %d at %.2f tiles: %s%s%s", n.strikes, far,
            body.isDoShove() ? body.isAimAtFloor() ? "a stomp" : "a shove" : held == null ? "bare hands" : held.getType(),
            n.low ? n.hips ? ", at its body" : ", at its head" : "",
            body.isCriticalHit() ? ", a critical one" : ""));
    }

    /** Hit in the moment of the blow, the swing never comes, and the game would wait for it for ever. */
    private static void freeStuck(Npc n, IsoPlayer body, AIBrainPlayerControlVars vars) {
        if (!body.isAttackStarted() || body.isPerformingAttackAnimation() || body.isCurrentState(SwipeStatePlayer.instance())
            || Clock.nanos() - n.struck < STUCK) return;
        body.setAttackStarted(false);
        body.setInitiateAttack(false);
        body.setAttackType(AttackType.NONE);
        body.setDoShove(false);
        vars.initiateAttack = false;
        n.swings = false;
        n.low = false;
        n.note("my blow never came, I can strike again");
    }

    /** What SwipeStatePlayer does for a real player when the weapon has come to where the blow lands: whom does it meet? */
    static void lands(Npc n, IsoPlayer body, SwipeStatePlayer swing, AttackType type) {
        if (body.get(SwipeStatePlayer.ATTACKED)) return;    // once for each blow
        CombatManager combat = CombatManager.getInstance();
        HandWeapon weapon = combat.getWeapon(body);
        if (weapon == null || weapon.hasTag(ItemTag.FAKE_WEAPON)) return;
        n.swings = false;
        n.met = "";
        IsoZombie prey = n.foe instanceof IsoZombie z ? z : null;
        float health = prey == null ? 0 : prey.getHealth();
        // SwipeStatePlayer.enter asks this of a real player only; a stomp without it does no harm
        if (body.isDoShove() && body.isAimAtFloor() && body.targetOnGround != null) body.setShoveStompAnim(true);
        boolean shot = weapon.isAimedFirearm();
        if (!shot && !n.low && !body.isDoShove()) learn(n, weapon);
        float before = shot ? Shot.health(n.foe) : 0;
        if (shot && body.getBallisticsController() == null) body.updateBallistics();    // the game takes it for granted
        int index = body.playerIndex;
        body.playerIndex = Bodies.INSIDE;   // a weapon may break in its hands: see Bodies.equip
        try {
            combat.attackCollisionCheck(body, weapon, swing, type);
        } finally {
            body.playerIndex = index;
            n.low = false;
        }
        n.landed++;
        if (shot) {
            n.note(Shot.told(n, body, weapon, before));
            return;
        }
        if (body.getLastHitCount() > 0) {
            if (!n.met.isEmpty()) Down.sound(body, weapon);
            if (prey != null) n.note(String.format(Locale.ROOT, "blow %d%s: its health %.2f -> %.2f%s", n.strikes,
                n.met.isEmpty() ? "" : " met " + n.met, health, prey.getHealth(), prey.isDead() ? ", dead" : ""));
            else if (!n.met.isEmpty()) n.note(String.format(Locale.ROOT, "blow %d met %s", n.strikes, n.met));
            return;
        }
        IsoGameCharacter foe = n.foe;
        n.note(String.format(Locale.ROOT, "blow %d met nobody%s", n.strikes, foe == null ? ""
            : String.format(Locale.ROOT, ", the foe is at %.2f tiles", Math.hypot(foe.getX() - body.getX(), foe.getY() - body.getY()))));
    }

    /** What SwipeStatePlayer does for a real player: one sound for each blow. */
    static void heard(IsoPlayer body, String sound) {
        if (body.getVariableBoolean(HEARD)) return;
        body.setVariable(HEARD, true);
        HandWeapon weapon = CombatManager.getInstance().getWeapon(body);
        if (weapon == null) return;
        String own = sound == null || sound.isBlank() ? null : weapon.getSoundByID(sound);
        body.playSound(own != null ? own : weapon.getSwingSound());
    }

    static boolean striking(IsoPlayer body) {
        return body.isAttackStarted() || body.isPerformingAttackAnimation();
    }

    /** Nothing to walk into on the straight line between the two, and both on one floor. */
    static boolean clear(IsoPlayer body, IsoGameCharacter foe) {
        int z = (int) Math.floor(body.getZ());
        return Math.abs(body.getZ() - foe.getZ()) < 0.5f
            && !PolygonalMap2.instance.lineClearCollide(body.getX(), body.getY(), foe.getX(), foe.getY(), z, foe);
    }
}
