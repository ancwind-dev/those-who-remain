import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import se.krka.kahlua.j2se.J2SEPlatform;
import se.krka.kahlua.luaj.compiler.LuaCompiler;
import se.krka.kahlua.vm.KahluaTable;
import se.krka.kahlua.vm.KahluaThread;
import zombie.sandbox.CustomSandboxOptions;

/**
 * Are the things in Wardrobe.lua things of the game, clothes with a place on the body, and weapons weapons? And does the game's own
 * parser read our sandbox options? java -cp projectzomboid.jar NamesRun.java game-folder Wardrobe.lua sandbox-options.txt
 */
public final class NamesRun {
    public static void main(String[] args) throws Exception {
        Map<String, String> items = new HashMap<>();
        Pattern item = Pattern.compile("\\bitem\\s+(\\S+)\\s*\\{((?:[^{}]|\\{(?:[^{}]|\\{[^{}]*})*})*)}");
        List<Path> scripts;
        try (var all = Files.walk(Path.of(args[0], "media", "scripts"))) { scripts = all.filter(p -> p.toString().endsWith(".txt")).toList(); }
        for (Path p : scripts) {
            Matcher m = item.matcher(new String(Files.readAllBytes(p), java.nio.charset.StandardCharsets.UTF_8));
            while (m.find()) items.put(m.group(1), m.group(2));
        }
        J2SEPlatform platform = new J2SEPlatform();
        KahluaTable env = platform.newEnvironment();
        KahluaThread thread = new KahluaThread(platform, env);
        run(thread, env, "ThoseWhoRemain = {} Events = { OnGameStart = { Add = function() end } } function ZombRand(a, b) return b and a or 0 end");
        run(thread, env, Files.readString(Path.of(args[1])));
        run(thread, env, "clothes, weapons, things = ThoseWhoRemain.Wardrobe.all()");
        List<String> wrong = new ArrayList<>();
        int count = 0;
        for (String kind : new String[] { "clothes", "weapons", "things" }) {
            var names = ((KahluaTable) env.rawget(kind)).iterator();
            while (names.advance()) {
                String name = String.valueOf(names.getKey()), text = items.get(name);
                count++;
                if (text == null) wrong.add(name + " is not in the game");
                else if (kind.equals("clothes") && !text.contains("BodyLocation") && !text.contains("CanBeEquipped")) wrong.add(name + " cannot be worn");
                else if (kind.equals("weapons") && !text.contains("MinDamage")) wrong.add(name + " is no weapon");
            }
        }
        var parse = CustomSandboxOptions.class.getDeclaredMethod("parse", String.class);
        parse.setAccessible(true);
        StringBuilder text = new StringBuilder();
        for (String line : Files.readAllLines(Path.of(args[2]))) text.append(line);
        parse.invoke(CustomSandboxOptions.instance, text.toString());
        var options = CustomSandboxOptions.class.getDeclaredField("options");
        options.setAccessible(true);
        int known = ((List<?>) options.get(CustomSandboxOptions.instance)).size();
        if (known != 2) wrong.add("the game reads " + known + " sandbox options of 2");
        wrong.forEach(w -> System.out.println("  FAIL  " + w));
        if (wrong.isEmpty()) System.out.println("  ok    " + count + " things in the wardrobe, " + known + " sandbox options");
        System.exit(wrong.isEmpty() ? 0 : 1);
    }

    private static void run(KahluaThread thread, KahluaTable env, String lua) throws Exception {
        Object[] result = thread.pcall(LuaCompiler.loadstring(lua, "names", env), new Object[0]);
        if (result[0] != Boolean.TRUE) throw new IllegalStateException(String.valueOf(result[1]));
    }
}
