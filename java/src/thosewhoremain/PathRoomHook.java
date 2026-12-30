package thosewhoremain;

import me.zed_0xff.zombie_buddy.Patch;

/**
 * The game has room for 191 points of a way; a longer one is a BufferOverflowException in its log and no way at all
 * (seen in game, Kin 0.0.9). Runs once per world, when the pathfinding thread begins: nobody else uses that buffer.
 * Not at findPath: PZ_Optimization edits that one.
 */
@Patch(className = "zombie.pathfind.nativeCode.PathfindNativeThread", methodName = "run")
public final class PathRoomHook {
    private PathRoomHook() {}

    @Patch.OnEnter
    public static void enter(@Patch.This Object self) {
        Bodies.roomForPath(self);
    }
}
