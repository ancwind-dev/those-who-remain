package thosewhoremain;

import java.util.List;
import java.util.Locale;
import zombie.AttackType;
import zombie.ai.AIBrainPlayerControlVars;
import zombie.ai.states.PlayerHitReactionPVPState;
import zombie.ai.states.PlayerHitReactionState;
import zombie.ai.states.SwipeStatePlayer;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoPlayer;
import zombie.core.skinnedmodel.animation.AnimationPlayer;
import zombie.inventory.InventoryItem;
import zombie.iso.Vector2;
import zombie.pathfind.PolygonalMap2;

/**
 * The fighting stance of a body: what a player does with the right mouse button held. It looks at its foe, steps in any
 * direction without turning away, and strikes. When to do what is decided in Lua (Fight.lua), a few times a second; here
 * it is carried out in every update. The blow itself, whom it hits and what it does to them is the game's: AttemptAttack,
 * under the conditions the game sets the player in IsoPlayer.updateInternal2, where this branch is closed to an NPC.
 */
final class Fight {
    /** While its animation is one of these a body can neither aim nor step nor strike: how the game's names for them begin. */
    private static final List<String> HELPLESS = List.of("hitreaction", "knockeddown", "onground", "getup", "fall", "bumped",
        "collide", "death", "climb");
    /** A wish to strike is forgotten after this: the foe has moved on. */
    private static final long WISH = 300_000_000L;
    /** Facing the foe well enough to strike: the cosine. */
    private static final float FACING = 0.85f;
    /** The game was told to strike and has not begun after this: something came in between. */
    private static final long STUCK = 1_500_000_000L;

    static final Vector2 STEP = new Vector2();

    private Fight() {}

    static void stance(Npc n, IsoGameCharacter foe) {
        n.foe = foe;
        n.ahead = 0;
        n.side = 0;
        n.wish = 0;
    }

    static void wish(Npc n, boolean shove) {
        n.wish = System.nanoTime() + WISH;
        n.shove = shove;
    }

    /** One update. True: in the stance, and the controls are filled in. Must run while the game takes the body for number INSIDE. */
    static boolean controls(Npc n, IsoPlayer body, AIBrainPlayerControlVars vars) {
        // The game copies this into the body right after: a blow that has just been struck would be taken back
        vars.initiateAttack = body.isInitiateAttack();
        vars.aiming = false;
        freeStuck(n, body, vars);
        IsoGameCharacter foe = n.foe;
        if (foe == null || body.hasPath()) return false;
        if (foe.isDead() || foe.getCurrentSquare() == null) {
            stance(n, null);
            return false;
        }
        AnimationPlayer bones = body.getAnimationPlayer();
        if (helpless(body) || bones == null || !bones.isReady()) return false;
        float dx = foe.getX() - body.getX(), dy = foe.getY() - body.getY();
        float far = (float) Math.hypot(dx, dy);
        if (far < 0.01f) return false;
        dx /= far;
        dy /= far;
        vars.aiming = true;
        vars.running = false;
        body.setForwardDirection(dx, dy);
        turned(dx, dy, bones);
        boolean faces = STEP.y >= FACING;
        float mx = dx * n.ahead - dy * n.side, my = dy * n.ahead + dx * n.side;
        boolean steps = mx != 0 || my != 0;
        if (steps) turned(mx, my, bones);
        vars.strafeX = steps ? STEP.x : 0;
        vars.strafeY = steps ? STEP.y : 0;
        vars.justMoved = steps;
        n.moved = steps ? 0.5f : 0;
        if (n.wish != 0) {
            if (System.nanoTime() > n.wish) n.wish = 0;
            else if (faces && ready(body)) strike(n, body, vars, far);
        }
        return true;
    }

    /** A direction in the world as the game's animations want it, x to the right and y ahead: IsoPlayer.updateMovementFromInput. */
    static void turned(float x, float y, AnimationPlayer bones) {
        STEP.set(x, -y);
        STEP.normalize();
        STEP.rotate(bones.getRenderedAngle());
    }

    private static boolean helpless(IsoPlayer body) {
        String state = body.getCurrentActionContextStateName();
        if (state != null) for (String begin : HELPLESS) if (state.startsWith(begin)) return true;
        return body.isKnockedDown() || body.isOnFloor() || body.isCurrentState(PlayerHitReactionState.instance())
            || body.isCurrentState(PlayerHitReactionPVPState.instance());
    }

    /** What the game asks of a player who presses the button. */
    private static boolean ready(IsoPlayer body) {
        return !body.isAttackStarted() && body.getRecoilDelay() <= 0 && body.getMeleeDelay() <= 0 && body.CanAttack();
    }

    private static void strike(Npc n, IsoPlayer body, AIBrainPlayerControlVars vars, float far) {
        n.wish = 0;
        if (n.shove) body.setDoShove(true);
        body.AttemptAttack(0);
        vars.initiateAttack = body.isInitiateAttack();
        if (!body.isAttackStarted()) {
            body.setDoShove(false);
            n.note("I wanted to strike and the game did not let me");
            return;
        }
        n.strikes++;
        n.struck = System.nanoTime();
        InventoryItem held = body.getPrimaryHandItem();
        n.note(String.format(Locale.ROOT, "strike %d at %.2f tiles: %s%s", n.strikes, far,
            body.isDoShove() ? body.isAimAtFloor() ? "a stomp" : "a shove" : held == null ? "bare hands" : held.getType(),
            body.isCriticalHit() ? ", a critical one" : ""));
    }

    /** Hit in the moment of the blow, the swing never comes, and the game would wait for it for ever. */
    private static void freeStuck(Npc n, IsoPlayer body, AIBrainPlayerControlVars vars) {
        if (!body.isAttackStarted() || body.isPerformingAttackAnimation() || body.isCurrentState(SwipeStatePlayer.instance())
            || System.nanoTime() - n.struck < STUCK) return;
        body.setAttackStarted(false);
        body.setInitiateAttack(false);
        body.setAttackType(AttackType.NONE);
        body.setDoShove(false);
        vars.initiateAttack = false;
        n.note("my blow never came, I can strike again");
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
