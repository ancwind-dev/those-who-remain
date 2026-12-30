import java.nio.file.Files;
import java.nio.file.Path;
import se.krka.kahlua.j2se.J2SEPlatform;
import se.krka.kahlua.luaj.compiler.LuaCompiler;
import se.krka.kahlua.vm.KahluaTable;
import se.krka.kahlua.vm.KahluaThread;

/** Runs Lua files one after another in the game's Lua engine: java -cp projectzomboid.jar LuaRun.java a.lua b.lua */
public final class LuaRun {
    public static void main(String[] args) throws Exception {
        J2SEPlatform platform = new J2SEPlatform();
        KahluaTable env = platform.newEnvironment();
        KahluaThread thread = new KahluaThread(platform, env);
        for (String file : args) {
            var closure = LuaCompiler.loadstring(Files.readString(Path.of(file)), Path.of(file).getFileName().toString(), env);
            Object[] result = thread.pcall(closure, new Object[0]);
            if (result[0] != Boolean.TRUE) {
                System.out.println("FAIL " + file);
                for (Object o : result) System.out.println("  " + o);
                tail(env);
                System.exit(1);
            }
        }
        Object done = env.rawget("done");
        System.out.println(done == null ? "FAIL: the last file did not set done" : "  ok    " + done);
        System.exit(done == null ? 1 : 0);
    }

    /** What the mod wrote to its journal last. */
    private static void tail(KahluaTable env) {
        if (!(env.rawget("files") instanceof KahluaTable files)) return;
        var names = files.iterator();
        while (names.advance()) {
            String[] lines = String.valueOf(names.getValue()).split("\\R");
            for (int i = Math.max(0, lines.length - 25); i < lines.length; i++) System.out.println("  | " + lines[i]);
        }
    }
}
