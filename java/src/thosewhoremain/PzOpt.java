package thosewhoremain;

import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Collections;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Properties;

/**
 * PZ_Optimization (xD3I): whether it is installed in the game folder, whether its overrides are live in this run, and
 * which game methods it edits.
 *
 * Installed: pzopt\build-info.properties exists. Active: its PerformanceSettings override (with getPzoptOption) is the
 * one the game loaded. Installed but not active means the game runs stock: usually ZombieBuddy's agent started first
 * (it loads classes pzopt replaces), or the game was updated and pzopt was not.
 */
public final class PzOpt {
    private static final String MARKER_CLASS = "zombie.core.PerformanceSettings";
    private static final String MARKER_METHOD = "getPzoptOption";

    public final boolean installed;
    public final boolean active;
    public final String revision;
    /** "zombie/iso/IsoPuddles#render" -> the pzopt keys its mod-compat scan switches off when a mod patches it. */
    public final Map<String, String> editedMethods;

    private PzOpt(boolean installed, boolean active, String revision, Map<String, String> editedMethods) {
        this.installed = installed;
        this.active = active;
        this.revision = revision;
        this.editedMethods = editedMethods;
    }

    static PzOpt detect(Path gameDir, ClassLoader loader) {
        return detect(gameDir, loader, null);
    }

    /**
     * fallbackList: an override-methods.properties to use when pzopt is not installed in this game folder (the build
     * passes the snapshot in references\pzopt, so the audit still guards PZ_Optimization users). Null in game.
     */
    static PzOpt detect(Path gameDir, ClassLoader loader, Path fallbackList) {
        Path dir = gameDir.resolve("pzopt");
        Properties info = load(dir.resolve("build-info.properties"));
        boolean installed = info != null;
        String revision = info == null ? null : info.getProperty("revision");
        Path list = installed || fallbackList == null ? dir.resolve("override-methods.properties") : fallbackList;
        return new PzOpt(installed, hasMarker(loader), revision, editedMethods(list));
    }

    /** The edited-method key for a patch target: "zombie.iso.IsoPuddles", "render" -> "zombie/iso/IsoPuddles#render". */
    static String key(String className, String methodName) {
        return className.replace('.', '/') + "#" + methodName;
    }

    private static boolean hasMarker(ClassLoader loader) {
        try {
            Class<?> cls = Class.forName(MARKER_CLASS, false, loader);
            for (var m : cls.getDeclaredMethods()) {
                if (m.getName().equals(MARKER_METHOD)) return true;
            }
        } catch (Throwable t) {
            // no game classes (a unit run) or a broken class: not active
        }
        return false;
    }

    // Duplicate keys (overloads) are fine: the value is the same set of switches.
    private static Map<String, String> editedMethods(Path file) {
        if (!Files.isRegularFile(file)) return Collections.emptyMap();
        Map<String, String> map = new HashMap<>();
        try {
            List<String> lines = Files.readAllLines(file, StandardCharsets.UTF_8);
            for (String line : lines) {
                line = line.trim();
                if (line.isEmpty() || line.startsWith("#")) continue;
                int eq = line.indexOf('=');
                if (eq <= 0) continue;
                String keys = line.substring(eq + 1).trim();
                map.merge(line.substring(0, eq).trim(), keys, (a, b) -> a.isEmpty() ? b : a);
            }
        } catch (IOException e) {
            Log.warn("cannot read " + file + ": " + e);
        }
        return Collections.unmodifiableMap(map);
    }

    private static Properties load(Path file) {
        if (!Files.isRegularFile(file)) return null;
        Properties p = new Properties();
        try (InputStream in = Files.newInputStream(file)) {
            p.load(in);
            return p;
        } catch (IOException e) {
            Log.warn("cannot read " + file + ": " + e);
            return null;
        }
    }
}
