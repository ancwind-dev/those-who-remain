package thosewhoremain;

import zombie.GameTime;

/**
 * The time of the world for what a body does by the moment: it stands still in a pause and runs faster when the player speeds
 * the game up. (Up to 0.4.3 this went by the clock on the wall: with time sped up 20 times a body had its eyes open
 * once in four seconds, and three sprinters stood before it out of nowhere.)
 */
final class Clock {
    private static final long LONGEST = 250_000_000L;

    private static long nanos = 1_000_000_000L, last;

    private Clock() {}

    /** Once per tick. */
    static void tick() {
        long real = System.nanoTime();
        long passed = Math.max(0, Math.min(LONGEST, real - last));
        last = real;
        if (!GameTime.isGamePaused()) nanos += (long) (passed * Math.max(1, times()));
    }

    static long nanos() {
        return nanos;
    }

    static long millis() {
        return nanos / 1_000_000;
    }

    /** So many times as fast as usual. */
    static float times() {
        return GameTime.getInstance().getTrueMultiplier();
    }
}
