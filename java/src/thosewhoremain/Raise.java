package thosewhoremain;

import java.util.List;
import zombie.characters.IsoPlayer;
import zombie.core.skinnedmodel.animation.AnimationPlayer;
import zombie.core.skinnedmodel.animation.AnimationTrack;

/**
 * Raising the weapon against a human. In the game a blow lands a quarter into its animation, 0.1 to 0.2 s after the click:
 * right for the one who clicks, but nobody can see it coming (0.1.2: "it had not even swung and I was hurt"). So the
 * weapon goes up slower, by about what it takes a human to react; from the blow on everything runs at its own speed.
 * The game reads the speed of an animation only when it begins, hence the running one is slowed.
 */
final class Raise {
    /** Seconds on top of what the animation takes to the blow. */
    static final float REACT = 0.25f;
    /** AnimSets/player: the part of the animation at which AttackCollisionCheck comes. */
    private static final float BLOW = 0.25f, SHOVE = 0.15f;

    private Raise() {}

    /** Every update. seconds: how long the last one took in the game. */
    static void update(Npc n, IsoPlayer body, float seconds) {
        if (!n.raises && n.slowed.isEmpty()) return;
        AnimationPlayer bones = body.getAnimationPlayer();
        if (bones == null || !bones.isReady()) return;
        List<AnimationTrack> tracks = bones.getMultiTrack().getTracks();
        if (!n.raises || !n.swings) {
            for (AnimationTrack track : tracks) {
                Float own = n.slowed.get(track);
                if (own != null) track.setSpeedDelta(own);
            }
            n.slowed.clear();
            n.raises = false;
            return;
        }
        n.raised += seconds;
        for (AnimationTrack track : tracks) {
            float at = lands(track.getName());
            float part = track.getCurrentTimeFraction();
            if (at == 0 || part >= at) continue;
            float own = n.slowed.computeIfAbsent(track, AnimationTrack::getSpeedDelta);
            track.setSpeedDelta(speed(part, at, track.getDuration(), own, n.raised));
        }
    }

    /** At which part of it this animation strikes, 0: it is no blow. */
    static float lands(String animation) {
        if (animation == null || animation.contains("Stamp")) return 0;
        return animation.contains("_Attack") ? BLOW : animation.contains("Shove") ? SHOVE : 0;
    }

    /** So fast that the blow lands REACT later than at its own speed; never faster than that. */
    static float speed(float part, float at, float duration, float own, float raised) {
        if (own <= 0 || duration <= 0) return own;
        float left = at * duration / own + REACT - raised;
        return left <= 0 ? own : Math.min(own, (at - part) * duration / left);
    }
}
