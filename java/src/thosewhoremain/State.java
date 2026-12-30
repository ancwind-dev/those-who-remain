package thosewhoremain;

import java.util.Collections;
import java.util.List;

/** What Main found at start, read by RemainNative for Lua. Written once on the loading thread. */
final class State {
    static volatile boolean ready;
    static volatile String error;
    static volatile String version = "dev";
    static volatile PzOpt pzopt;
    static volatile List<PatchAudit.Entry> audit = Collections.emptyList();

    private State() {}

    static void fail(String message) {
        ready = false;
        error = message;
    }
}
