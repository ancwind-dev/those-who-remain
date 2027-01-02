import java.nio.file.Files;
import java.nio.file.Path;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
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
        KahluaTable known = platform.newTable();
        env.rawset("known", known);
        for (String file : args) {
            if (file.endsWith(".json")) {
                texts(file, known, platform);
                continue;
            }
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

    private static final Pattern TEXT = Pattern.compile("^\\s*\"([^\"]+)\": \"((?:[^\"\\\\]|\\\\.)*)\",?$", Pattern.MULTILINE);

    /** known[key]: which of %1, %2 ... its text has, such as "12"; in every language the same, or the run ends here. */
    private static void texts(String file, KahluaTable known, J2SEPlatform platform) throws Exception {
        Matcher m = TEXT.matcher(Files.readString(Path.of(file)).replace("\r", ""));
        boolean first = known.rawget("languages") == null;
        int count = 0;
        StringBuilder wrong = new StringBuilder();
        while (m.find()) {
            StringBuilder holes = new StringBuilder();
            for (int i = 1; i < 10; i++) if (m.group(2).contains("%" + i)) holes.append(i);
            count++;
            if (first) known.rawset(m.group(1), holes.toString());
            else if (!holes.toString().equals(known.rawget(m.group(1)))) wrong.append(' ').append(m.group(1));
        }
        if (first) {
            known.rawset("languages", 1.0);
            known.rawset("count", (double) count);
        } else if (wrong.length() > 0 || count != ((Double) known.rawget("count")).intValue()) {
            System.out.println("FAIL " + file + ": " + count + " texts, the other language has " + known.rawget("count") + "; not the same:" + wrong);
            System.exit(1);
        }
    }

    /** What the mod wrote to its journal last. */
    private static void tail(KahluaTable env) {
        if (!(env.rawget("files") instanceof KahluaTable files)) return;
        var names = files.iterator();
        while (names.advance()) {
            if (!String.valueOf(names.getKey()).startsWith("journal_")) continue;
            String[] lines = String.valueOf(names.getValue()).split("\\R");
            for (int i = Math.max(0, lines.length - 60); i < lines.length; i++) System.out.println("  | " + lines[i]);
        }
    }
}
