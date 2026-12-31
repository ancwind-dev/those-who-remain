package thosewhoremain;

import java.lang.reflect.Field;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Comparator;
import java.util.List;
import java.util.function.Supplier;
import se.krka.kahlua.j2se.J2SEPlatform;
import se.krka.kahlua.vm.KahluaTable;
import zombie.core.skinnedmodel.advancedanimation.AdvancedAnimator;
import zombie.core.skinnedmodel.advancedanimation.AnimLayer;
import zombie.core.skinnedmodel.advancedanimation.SubLayerSlot;

/** The file with the NPCs, with the game's own Lua tables: written, read, damaged, cut short, from another version. */
public final class StoreRun {
    private static final J2SEPlatform PLATFORM = new J2SEPlatform();
    private static final Supplier<KahluaTable> TABLES = PLATFORM::newTable;
    private static int failed;

    private static void check(boolean good, String what) {
        if (good) return;
        failed++;
        System.out.println("  FAIL  " + what);
    }

    private static byte[] body(int length, int seed) {
        byte[] b = new byte[length];
        new java.util.Random(seed).nextBytes(b);
        return b;
    }

    /** Removed bodies give their skeletons back, all of them, and only after a while. The game's own class, never set up. */
    @SuppressWarnings("unchecked")
    private static void skeletons() throws Exception {
        var f = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        f.setAccessible(true);
        var unsafe = (sun.misc.Unsafe) f.get(null);
        long now = 1_000_000_000_000L;
        List<zombie.util.PooledObject> lent = new ArrayList<>();
        for (int i = 0; i < 16; i++) {
            var body = (zombie.characters.IsoPlayer) unsafe.allocateInstance(zombie.characters.IsoPlayer.class);
            Field map = null;
            for (Class<?> k = body.getClass(); map == null; k = k.getSuperclass()) {
                for (Field each : k.getDeclaredFields()) if (each.getName().equals("ecsComponentMap")) map = each;
            }
            unsafe.putObject(body, unsafe.objectFieldOffset(map), new java.util.HashMap<>());
            body.setECSComponent(new zombie.characters.component.StateMachineComponent(body));
            AdvancedAnimator animator = body.getAdvancedAnimator();
            Field[] layers = Bodies.findLayers();
            AnimLayer root = AnimLayer.alloc(body, animator);
            SubLayerSlot above = SubLayerSlot.alloc(body, animator);
            layers[0].set(animator, root);
            ((List<SubLayerSlot>) layers[1].get(animator)).add(above);
            lent.addAll(List.of(root, above, above.animLayer));
            Bodies.LEAVING.put(body, now);
        }
        check(Bodies.returnSkeletons(now + 1_000_000_000L) == 0 && Bodies.LEAVING.size() == 16, "skeletons wait for the last frames");
        check(Bodies.returnSkeletons(now + 4_000_000_000L) == 16 && Bodies.LEAVING.isEmpty(), "every skeleton is given back");
        Field owner = AnimLayer.class.getDeclaredField("character");
        owner.setAccessible(true);
        for (var each : lent) {
            check(each.isFree() && (!(each instanceof AnimLayer) || owner.get(each) == null), "every layer is given back and names nobody");
        }
    }

    /** A zombie back in the pool forgets one of ours it noticed last, and only one of ours. */
    private static void reuse() throws Exception {
        var f = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        f.setAccessible(true);
        var unsafe = (sun.misc.Unsafe) f.get(null);
        var walker = (zombie.characters.IsoZombie) unsafe.allocateInstance(zombie.characters.IsoZombie.class);
        var npc = (zombie.characters.IsoPlayer) unsafe.allocateInstance(zombie.characters.IsoPlayer.class);
        var player = (zombie.characters.IsoPlayer) unsafe.allocateInstance(zombie.characters.IsoPlayer.class);
        zombie.characters.IsoPlayer.players[0] = player;
        walker.spottedLast = npc;
        Bodies.reused(walker);
        check(walker.spottedLast == null, "a zombie used again forgets an NPC");
        walker.spottedLast = player;
        Bodies.reused(walker);
        check(walker.spottedLast == player, "the real player is the game's own business");
        zombie.characters.IsoPlayer.players[0] = null;
    }

    /** A step in the fighting stance: ahead is ahead, whichever way the body looks. The game's own class for the angle. */
    private static void steps() throws Exception {
        var f = sun.misc.Unsafe.class.getDeclaredField("theUnsafe");
        f.setAccessible(true);
        var bones = (zombie.core.skinnedmodel.animation.AnimationPlayer) ((sun.misc.Unsafe) f.get(null))
            .allocateInstance(zombie.core.skinnedmodel.animation.AnimationPlayer.class);
        Field angle = bones.getClass().getDeclaredField("angle");
        angle.setAccessible(true);
        for (double a = -3; a <= 3; a += 0.5) {
            float x = (float) Math.cos(a), y = (float) Math.sin(a);
            angle.setFloat(bones, (float) a);
            Fight.turned(x, y, bones);
            check(Math.abs(Fight.STEP.x) < 0.01 && Fight.STEP.y > 0.99, "a step ahead, looking " + a);
            Fight.turned(-x, -y, bones);
            check(Math.abs(Fight.STEP.x) < 0.01 && Fight.STEP.y < -0.99, "a step back, looking " + a);
            Fight.turned(-y, x, bones);
            check(Math.abs(Fight.STEP.x) > 0.99 && Math.abs(Fight.STEP.y) < 0.01, "a step aside, looking " + a);
        }
    }

    private static KahluaTable npc(String name, int length) {
        KahluaTable searched = TABLES.get();
        for (int i = 0; i < 5000; i++) searched.rawset("12,34,0 crate " + i, true);
        KahluaTable known = TABLES.get();
        known.rawset("searched", searched);
        KahluaTable r = TABLES.get();
        r.rawset("name", name);
        r.rawset("x", 12.5);
        r.rawset("fight", false);
        r.rawset("known", known);
        r.rawset("body", new Packed(body(length, length), 244));
        r.rawset("junk", new Object());   // must not stop the others
        return r;
    }

    private static KahluaTable list(KahluaTable... all) {
        KahluaTable t = TABLES.get();
        for (int i = 0; i < all.length; i++) t.rawset(i + 1, all[i]);
        return t;
    }

    private static boolean same(Store.Found found, String... names) {
        if (found == null || found.count() != names.length || found.records().len() != names.length) return false;
        for (int i = 0; i < names.length; i++) {
            KahluaTable r = (KahluaTable) found.records().rawget(i + 1);
            if (!names[i].equals(r.rawget("name"))) return false;
        }
        return true;
    }

    private static long bad(Path folder) throws Exception {
        try (var files = Files.list(folder)) {
            return files.filter(p -> p.getFileName().toString().contains(".bad-")).count();
        }
    }

    public static void main(String[] args) throws Exception {
        skeletons();
        reuse();
        steps();
        Path folder = Files.createTempDirectory("twrstore");
        try {
            run(folder);
        } finally {
            try (var files = Files.walk(folder)) {
                for (Path p : files.sorted(Comparator.reverseOrder()).toList()) Files.delete(p);
            }
        }
        frames();
        System.out.println("  " + (failed == 0 ? "ok  " : "FAIL") + "  the file with the NPCs: written, read, damaged, cut short, newer; the frame counter");
        System.exit(failed == 0 ? 0 : 1);
    }

    /** 99 frames of 10 ms, one of 110, and a loading screen that is none. */
    private static void frames() {
        Frames f = new Frames();
        long now = 5_000_000;
        f.begin(now, 1_000_000, 10);
        for (int i = 0; i < 99; i++) f.frame(now += 10_000_000);
        f.frame(now += 110_000_000);
        f.frame(now + 3_000_000_000L);
        String said = f.end(101_000_000, 210);
        check(said.equals("frames=100 fps=90.9 avg=11.00 median=10.00 p99=110.00 max=110.00 ms | bodies: 1.000 ms per frame, 0.500 ms per update"), said);
        f.begin(now, 0, 0);
        check(f.end(0, 0).equals("no frames"), "nothing measured");
    }

    private static void run(Path folder) throws Exception {
        Path file = folder.resolve(Store.FILE);
        Path before = folder.resolve(Store.FILE + ".bak");
        check(Store.read(folder, TABLES) == null, "a save without NPCs");

        // A body longer than a string of the game may be, a name in Cyrillic
        byte[] one = Store.encode(list(npc("Имельда Киньонес", 300_000)), 244);
        Store.write(folder, one);
        Store.Found found = Store.read(folder, TABLES);
        check(same(found, "Имельда Киньонес") && found.trouble().isEmpty(), "one comes back");
        KahluaTable r = (KahluaTable) found.records().rawget(1);
        Packed packed = (Packed) r.rawget("body");
        check(Arrays.equals(packed.bytes, body(300_000, 300_000)) && packed.world == 244, "the body byte for byte");
        check(Double.valueOf(12.5).equals(r.rawget("x")) && Boolean.FALSE.equals(r.rawget("fight")), "numbers and switches");
        KahluaTable searched = (KahluaTable) ((KahluaTable) r.rawget("known")).rawget("searched");
        check(Boolean.TRUE.equals(searched.rawget("12,34,0 crate 4999")), "what it knows");
        check(Arrays.equals(Store.encode(found.records(), 244), Store.encode(found.records(), 244)), "the same twice");

        byte[] two = Store.encode(list(npc("A", 1000), npc("B", 2000)), 244);
        Store.write(folder, two);
        check(same(Store.read(folder, TABLES), "A", "B") && Files.exists(before), "two, and the file before is kept");

        // Damaged: the one before is used, the bad one is put aside
        byte[] broken = two.clone();
        broken[broken.length / 2] ^= 1;
        Files.write(file, broken);
        found = Store.read(folder, TABLES);
        check(same(found, "Имельда Киньонес") && found.trouble().contains("checksum") && bad(folder) == 1 && !Files.exists(file),
            "damaged: " + found.trouble());
        // The game died between the two renames
        found = Store.read(folder, TABLES);
        check(same(found, "Имельда Киньонес") && found.trouble().contains("missing"), "only the one before: " + found.trouble());

        // Both useless: nobody, but nothing is thrown away
        Files.write(file, Arrays.copyOf(two, 100));
        Files.write(before, "nonsense, but long enough to look at".getBytes(StandardCharsets.UTF_8));
        found = Store.read(folder, TABLES);
        check(found != null && found.count() == 0 && !found.trouble().isEmpty() && bad(folder) == 3, "both useless: " + found);

        // Written by a later version of the mod
        byte[] newer = two.clone();
        newer[7] = 99;
        Files.write(file, newer);
        found = Store.read(folder, TABLES);
        check(found.count() == 0 && found.trouble().contains("format 99") && bad(folder) == 4, "newer: " + found.trouble());

        // Nobody left is written down too
        Store.write(folder, Store.encode(list(), 244));
        found = Store.read(folder, TABLES);
        check(same(found) && found.trouble().isEmpty(), "nobody");

        try {
            KahluaTable empty = TABLES.get();
            empty.rawset("name", "no body");
            Store.encode(list(empty), 244);
            check(false, "a record without a body is refused");
        } catch (java.io.IOException e) {
            check(e.getMessage().contains("no body"), "why refused");
        }
    }
}
