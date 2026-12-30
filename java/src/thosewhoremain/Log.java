package thosewhoremain;

import java.util.ArrayDeque;

/** Lines to the game's console.txt (System.out goes there), all with one prefix so a log is easy to filter. */
public final class Log {
    private static final String PREFIX = "[TWR] ";

    private static final int MAX_NEWS = 100;
    private static final ArrayDeque<String> NEWS = new ArrayDeque<>();

    private Log() {}

    /** Warnings and errors not yet in the journal, oldest first; null when none. */
    static synchronized String take() {
        return NEWS.pollFirst();
    }

    private static synchronized void keep(String line) {
        if (NEWS.size() >= MAX_NEWS) NEWS.removeFirst();
        NEWS.addLast(line);
    }

    public static void info(String message) {
        System.out.println(PREFIX + message);
    }

    public static void warn(String message) {
        System.out.println(PREFIX + "WARN " + message);
        keep("WARN " + message);
    }

    public static void error(String message, Throwable t) {
        String line = "ERROR " + message + (t == null ? "" : ": " + t);
        System.out.println(PREFIX + line);
        keep(line + (t == null || t.getStackTrace().length == 0 ? "" : " at " + t.getStackTrace()[0]));
        if (t != null) t.printStackTrace(System.out);
    }
}
