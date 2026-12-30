package thosewhoremain;

/** A body as bytes, written by the game's own IsoPlayer.save. Lua only passes it around. */
public final class Packed {
    final byte[] bytes;
    /** The game's save version that wrote it: IsoPlayer.load reads older ones by it. */
    final int world;

    Packed(byte[] bytes, int world) {
        this.bytes = bytes;
        this.world = world;
    }
}
