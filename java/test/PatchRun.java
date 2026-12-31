import java.lang.classfile.ClassFile;
import java.lang.instrument.ClassFileTransformer;
import java.lang.instrument.Instrumentation;
import java.lang.reflect.Field;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.ProtectionDomain;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;

/**
 * Applies our patches with ZombieBuddy's own engine outside the game, then checks the resulting game classes:
 * each calls our Bodies and passes the bytecode verifier. Started by java\check.ps1 as an agent.
 */
public final class PatchRun {
    /** The game classes we patch, and how many calls of Bodies must be found in each. */
    private static final Map<String, Integer> CALLS = Map.ofEntries(
        Map.entry("zombie.characters.IsoPlayer", 7),
        Map.entry("zombie.characters.IsoGameCharacter", 1),
        Map.entry("zombie.characters.IsoZombie", 2),
        Map.entry("zombie.CombatManager", 4),
        Map.entry("zombie.core.physics.BallisticsController", 1),
        Map.entry("zombie.characters.component.AIComponent", 1),
        Map.entry("zombie.characters.component.CharacterInputComponent", 2),
        Map.entry("zombie.iso.fboRenderChunk.FBORenderCell", 1),
        Map.entry("zombie.ai.states.OpenWindowState", 2),
        Map.entry("zombie.ai.states.SwipeStatePlayer", 2),
        Map.entry("zombie.pathfind.nativeCode.PathfindNativeThread", 1));
    private static Instrumentation inst;

    public static void premain(String args, Instrumentation instrumentation) {
        inst = instrumentation;
    }

    public static void main(String[] args) throws Exception {
        ClassLoader loader = PatchRun.class.getClassLoader();
        Class<?> zb = Class.forName("me.zed_0xff.zombie_buddy.Loader", false, loader);
        Field f = zb.getDeclaredField("g_instrumentation");
        f.setAccessible(true);
        f.set(null, inst);
        Class.forName("me.zed_0xff.zombie_buddy.PatchEngine", true, loader)
            .getMethod("applyPatches", String.class, ClassLoader.class).invoke(null, "thosewhoremain", loader);

        Map<String, byte[]> seen = new TreeMap<>();
        ClassFileTransformer spy = new ClassFileTransformer() {
            @Override
            public byte[] transform(ClassLoader l, String name, Class<?> c, ProtectionDomain d, byte[] bytes) {
                if (name != null) for (String t : new TreeMap<>(CALLS).keySet()) if (name.equals(t.replace('.', '/'))) seen.put(t, bytes);
                return null;
            }
        };
        inst.addTransformer(spy, true);
        int bad = 0;
        int replaced = 0;
        for (String t : new TreeMap<>(CALLS).keySet()) {
            Class<?> c = Class.forName(t, false, loader);
            inst.retransformClasses(c);
            byte[] bytes = seen.get(t);
            int calls = 0;
            var model = ClassFile.of().parse(bytes);
            for (var m : model.methods()) {
                var code = m.code().orElse(null);
                if (code == null) continue;
                for (var e : code) {
                    if (e instanceof java.lang.classfile.instruction.InvokeInstruction i
                        && i.owner().asInternalName().equals("thosewhoremain/Bodies")) calls++;
                }
            }
            List<VerifyError> errors = ClassFile.of(ClassFile.ClassHierarchyResolverOption.of(
                java.lang.classfile.ClassHierarchyResolver.ofResourceParsing(loader))).verify(bytes);
            boolean ok = calls >= CALLS.get(t) && errors.isEmpty();
            if (!ok) bad++;
            boolean theirs = new String(bytes, java.nio.charset.StandardCharsets.ISO_8859_1).contains("pzopt/");
            if (theirs) replaced++;
            System.out.println((ok ? "  ok    " : "  FAIL  ") + t + ": " + calls + " call(s) of ours, "
                + errors.size() + " verify error(s)" + (theirs ? ", PZ_Optimization's version" : ""));
            errors.stream().limit(3).forEach(x -> System.out.println("        " + x.getMessage()));
            if (args.length > 0) Files.write(Path.of(args[0], t + ".class"), bytes);
        }
        // Private game method the bridge calls to draw a body
        Class.forName("zombie.iso.fboRenderChunk.FBORenderCell", false, loader)
            .getDeclaredMethod("renderPlayer", int.class, Class.forName("zombie.characters.IsoPlayer", false, loader));
        System.out.println("  ok    FBORenderCell.renderPlayer(int, IsoPlayer) is there");
        Class.forName("thosewhoremain.Bodies", false, loader).getMethod("findPathBuffer").invoke(null);
        System.out.println("  ok    PathfindNativeThread.pathBb is there");
        // With PZ_Optimization's agent in front some of the classes must be its own, or this run has checked nothing new
        if (Boolean.getBoolean("pzopt.expected") && replaced == 0) {
            bad++;
            System.out.println("  FAIL  PZ_Optimization's agent replaced none of the classes");
        }
        System.exit(bad == 0 ? 0 : 1);
    }
}
