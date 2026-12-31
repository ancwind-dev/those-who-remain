package thosewhoremain;

import java.util.List;
import zombie.characters.IsoPlayer;
import zombie.core.skinnedmodel.animation.AnimationPlayer;
import zombie.core.skinnedmodel.animation.AnimationTrack;

/**
 * Raising the weapon against a human. In the game a blow lands a quarter into its animation, 0.1 to 0.2 s after the click:
 * right for the one who clicks, hard to see for the one who is hit. So the weapon goes up a little slower than a player's,
 * and from the blow on everything runs at its own speed. By a part, not by a time: 0.1.3 added 0.25 s to every weapon, and
 * a bat went up three times slower than in the hands of the player.
 * The game reads the speed of an animation only when it begins, hence the running one is slowed.
 */
final class Raise {
    /** The weapon goes up with this part of its own speed. */
    static final float PART = 0.75f;
    /** AnimSets/player: the part of the animation at which AttackCollisionCheck comes. */
    private static final float BLOW = 0.25f, SHOVE = 0.15f;

    private Raise() {}

    /** Every update. */
    static void update(Npc n, IsoPlayer body) {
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
        for (AnimationTrack track : tracks) {
            float at = lands(track.getName());
            if (track.getCurrentTimeFraction() >= at || n.slowed.containsKey(track)) continue;
            n.slowed.put(track, track.getSpeedDelta());
            track.setSpeedDelta(track.getSpeedDelta() * PART);
        }
    }

    /** At which part of it this animation strikes, 0: it is no blow. */
    static float lands(String animation) {
        if (animation == null || animation.contains("Stamp")) return 0;
        return animation.contains("_Attack") ? BLOW : animation.contains("Shove") ? SHOVE : 0;
    }
}
