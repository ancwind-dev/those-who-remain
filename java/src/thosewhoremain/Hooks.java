package thosewhoremain;

/** How often each patch did something for one of our bodies: tells in game whether ZombieBuddy applied it. */
final class Hooks {
    static long update;
    static long base;
    static long breath;
    static long controls;
    static long music;
    static long threat;
    static long input;
    static long render;
    static long sight;
    static long window;
    static long pvp;
    static long blow;
    static long swing;
    static long floor;
    static long key;
    static long reuse;
    static long aim;
    static long reticle;
    static long chance;
    /** Set by the pathfinding thread, once per world. */
    static volatile boolean path;

    private Hooks() {}

    static String report() {
        return "update=" + update + " base=" + base + " breath=" + breath + " controls=" + controls + " music=" + music
            + " threat=" + threat + " input=" + input + " render=" + render + " sight=" + sight + " window=" + window + " pvp=" + pvp + " blow=" + blow
            + " swing=" + swing + " floor=" + floor + " key=" + key + " reuse=" + reuse + " aim=" + aim + " reticle=" + reticle
            + " chance=" + chance + " path=" + path;
    }

    /** The patches a living body feeds every update that have not run although it was updated; "" when all is well. */
    static String silent() {
        if (update == 0) return "update";
        StringBuilder out = new StringBuilder();
        if (base == 0) out.append(" base");
        if (breath == 0) out.append(" breath");
        if (controls == 0) out.append(" controls");
        if (music == 0) out.append(" music");
        if (threat == 0) out.append(" threat");
        if (input == 0) out.append(" input");
        if (render == 0) out.append(" render");
        if (!path) out.append(" path");
        return out.toString().trim();
    }
}
