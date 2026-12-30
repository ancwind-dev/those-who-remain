package thosewhoremain;

import java.util.Arrays;
import java.util.Locale;

/** Measures the time from one frame to the next, and what of it our bodies take. No game classes. */
final class Frames {
    private static final int MOST = 60_000;
    /** A longer one is a loading screen or a switch to another window, not a frame. */
    private static final double BREAK_MS = 2000;

    private double[] ms = new double[4096];
    private int count;
    private long last;
    private long bodyNanos;
    private long bodyUpdates;

    void begin(long now, long nanos, long updates) {
        count = 0;
        last = now;
        bodyNanos = nanos;
        bodyUpdates = updates;
    }

    void frame(long now) {
        double took = (now - last) / 1e6;
        last = now;
        if (took > BREAK_MS || count >= MOST) return;
        if (count == ms.length) ms = Arrays.copyOf(ms, count * 2);
        ms[count++] = took;
    }

    /** One line: frames, fps, average, median, the slowest hundredth, the slowest, and the share of the bodies. */
    String end(long nanos, long updates) {
        if (count == 0) return "no frames";
        double[] all = Arrays.copyOf(ms, count);
        Arrays.sort(all);
        double sum = 0;
        for (double v : all) sum += v;
        long n = updates - bodyUpdates;
        double body = (nanos - bodyNanos) / 1e6;
        return String.format(Locale.ROOT,
            "frames=%d fps=%.1f avg=%.2f median=%.2f p99=%.2f max=%.2f ms | bodies: %.3f ms per frame, %.3f ms per update",
            count, 1000 * count / sum, sum / count, all[count / 2], all[Math.min(count - 1, count * 99 / 100)], all[count - 1],
            body / count, n == 0 ? 0 : body / n);
    }
}
