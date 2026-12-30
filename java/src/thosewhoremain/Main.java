package thosewhoremain;

import java.nio.file.Path;
import java.util.List;

/**
 * Entry point: ZombieBuddy calls main() once when it loads the mod jar, then applies the @Patch classes.
 * Here: version, PZ_Optimization, the patch audit, one report in console.txt. Nothing here may throw into the loader.
 */
public final class Main {
    private Main() {}

    public static void main(String[] args) {
        try {
            start();
        } catch (Throwable t) {
            State.fail("start failed: " + t);
            Log.error("start failed", t);
        }
    }

    private static void start() {
        String version = Main.class.getPackage().getImplementationVersion();
        State.version = version == null ? "dev" : version;
        Log.info("Those Who Remain " + State.version + ", Lua API " + RemainNative.API_VERSION);

        Path gameDir = Path.of(System.getProperty("user.dir"));
        ClassLoader loader = Main.class.getClassLoader();
        PzOpt pzopt = PzOpt.detect(gameDir, loader);
        State.pzopt = pzopt;
        if (!pzopt.installed) {
            Log.info("PZ_Optimization: not installed");
        } else if (pzopt.active) {
            Log.info("PZ_Optimization: active, revision " + pzopt.revision);
        } else {
            Log.warn("PZ_Optimization: installed (revision " + pzopt.revision + ") but its overrides are not live:"
                + " the game runs stock. Usually ZombieBuddy's agent starts before pzopt-agent.jar; put pzopt first.");
        }

        List<PatchAudit.Entry> audit = PatchAudit.run(gameDir, pzopt, loader);
        State.audit = audit;
        for (PatchAudit.Entry e : audit) {
            if (e.problem() == null) Log.info("patch ok: " + e.target());
            else Log.warn("patch " + e.target() + ": " + e.problem());
        }
        State.ready = true;
    }
}
