package thosewhoremain;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.iso.fboRenderChunk.FBORenderCell;

/** The renderer draws IsoPlayer objects only from the list of real players: ours are drawn right after those. */
@Patch(className = "zombie.iso.fboRenderChunk.FBORenderCell", methodName = "renderPlayers")
public final class RenderHook {
    private RenderHook() {}

    @Patch.OnExit
    public static void exit(@Patch.This FBORenderCell self, @Patch.Argument(0) int playerIndex) {
        Bodies.renderBodies(self, playerIndex);
    }
}
