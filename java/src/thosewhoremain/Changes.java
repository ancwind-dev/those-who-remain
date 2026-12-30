package thosewhoremain;

import java.util.ArrayList;
import java.util.List;
import java.util.Locale;

/**
 * What one zombie does, as text for the journal: every change once. One that goes to and fro between the same two things
 * many times a second is written down as one line with a count (seen in game, Kin 0.0.24: 1100 lines of a zombie that could
 * not see round a tree whom it was about to bite). No game classes,.
 */
final class Changes {
    private static final long QUICK_MS = 300;
    private static final long QUIET_MS = 500;
    private static final long LONGEST_MS = 5000;

    private String last;
    private String before;
    private long at;
    private long since;
    private int count;

    /** The lines to write now, mostly none. */
    List<String> see(String now, long time) {
        List<String> out = new ArrayList<>();
        if (now.equals(last)) {
            if (count > 0 && time - at > QUIET_MS) out.addAll(rest());
            return out;
        }
        boolean back = now.equals(before) && time - at < QUICK_MS;
        if (back) {
            if (count++ == 0) since = at;
        } else {
            out.addAll(rest());
            out.add(last == null ? now : last + " -> " + now);
        }
        before = last;
        last = now;
        at = time;
        if (back && time - since > LONGEST_MS) out.addAll(rest());
        return out;
    }

    /** What has not been written yet. */
    List<String> rest() {
        if (count == 0) return List.of();
        String line = String.format(Locale.ROOT, "to and fro, %s <-> %s, %d times in %.1f s", before, last, count, (at - since) / 1000.0);
        count = 0;
        return List.of(line);
    }
}
