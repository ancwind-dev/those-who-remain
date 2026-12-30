import java.io.RandomAccessFile;
import java.lang.foreign.Arena;
import java.lang.foreign.MemorySegment;
import java.lang.foreign.ValueLayout;
import java.nio.ByteOrder;
import java.nio.channels.FileChannel;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;

/**
 * Who keeps the objects of a class in the memory? Reads a heap dump (jcmd PID GC.heap_dump FILE) and prints for each object
 * the shortest chain of references from a root of the JVM, the same chains together. Weak and soft references do not count.
 *   java -Xmx6g tools/HeapWho.java dump.hprof zombie.characters.IsoPlayer [field or class ...]
 * Fields named after it are taken as empty, objects of those classes (full names, with dots) as holding nothing: who would
 * still hold them if that one let go? Give the narrowest name: one field name, like inUse, may hide several holders.
 */
public final class HeapWho {
    static MemorySegment m;
    static final ValueLayout.OfInt I = ValueLayout.JAVA_INT_UNALIGNED.withOrder(ByteOrder.BIG_ENDIAN);
    static final ValueLayout.OfLong L = ValueLayout.JAVA_LONG_UNALIGNED.withOrder(ByteOrder.BIG_ENDIAN);
    static final ValueLayout.OfShort S = ValueLayout.JAVA_SHORT_UNALIGNED.withOrder(ByteOrder.BIG_ENDIAN);
    static final int[] SIZE = { 0, 0, 8, 0, 1, 2, 4, 8, 1, 2, 4, 8 };

    static final java.util.Set<String> IGNORED = new java.util.HashSet<>();

    static final class Cls {
        long id, parent;
        String name;
        String[] fields;
        int[] types;
        String[] statics;
        long[] values;
        /** Offsets of the references in an instance, with the fields of the parents, and their names. */
        int[] at;
        String[] names;
    }

    static final Map<Long, String> STRINGS = new HashMap<>();
    static final Map<Long, Long> NAMES = new HashMap<>();
    static final Map<Long, Cls> CLASSES = new HashMap<>();
    static long[] ids = new long[1 << 20];
    static long[] offs = new long[1 << 20];
    static int count;
    static final Map<Long, String> ROOTS = new java.util.LinkedHashMap<>();

    static int u1(long p) { return m.get(ValueLayout.JAVA_BYTE, p) & 255; }
    static int u2(long p) { return m.get(S, p) & 65535; }
    static int i4(long p) { return m.get(I, p); }
    static long id(long p) { return m.get(L, p); }

    static void object(long id, long off) {
        if (count == ids.length) {
            ids = Arrays.copyOf(ids, count * 2);
            offs = Arrays.copyOf(offs, count * 2);
        }
        ids[count] = id;
        offs[count++] = off;
    }

    static void segment(long p, long end) {
        while (p < end) {
            long start = p;
            int tag = u1(p++);
            switch (tag) {
                case 0xFF -> { ROOTS.putIfAbsent(id(p), "unknown root"); p += 8; }
                case 0x01 -> { ROOTS.putIfAbsent(id(p), "JNI global"); p += 16; }
                case 0x02 -> { ROOTS.putIfAbsent(id(p), "JNI local"); p += 16; }
                case 0x03 -> { ROOTS.putIfAbsent(id(p), "a local variable of a running method"); p += 16; }
                case 0x04, 0x06 -> { ROOTS.putIfAbsent(id(p), "native stack"); p += 12; }
                case 0x05 -> { ROOTS.putIfAbsent(id(p), "class"); p += 8; }
                case 0x07 -> { ROOTS.putIfAbsent(id(p), "monitor"); p += 8; }
                case 0x08 -> { ROOTS.putIfAbsent(id(p), "thread"); p += 16; }
                case 0x20 -> {
                    Cls c = new Cls();
                    c.id = id(p);
                    c.parent = id(p + 12);
                    p += 8 + 4 + 8 * 6 + 4;
                    int n = u2(p);
                    p += 2;
                    for (int i = 0; i < n; i++) p += 3 + SIZE[u1(p + 2)];
                    n = u2(p);
                    p += 2;
                    c.statics = new String[n];
                    c.values = new long[n];
                    for (int i = 0; i < n; i++) {
                        int t = u1(p + 8);
                        if (t == 2 && !IGNORED.contains(STRINGS.get(id(p)))) {
                            c.statics[i] = STRINGS.get(id(p));
                            c.values[i] = id(p + 9);
                        }
                        p += 9 + SIZE[t];
                    }
                    n = u2(p);
                    p += 2;
                    c.fields = new String[n];
                    c.types = new int[n];
                    for (int i = 0; i < n; i++, p += 9) {
                        c.fields[i] = STRINGS.get(id(p));
                        c.types[i] = u1(p + 8);
                    }
                    c.name = STRINGS.getOrDefault(NAMES.get(c.id), "?").replace('/', '.');
                    CLASSES.put(c.id, c);
                    object(c.id, start);
                }
                case 0x21 -> { object(id(p), start); p += 24 + (i4(p + 20) & 0xFFFFFFFFL); }
                case 0x22 -> { object(id(p), start); p += 24 + 8L * i4(p + 12); }
                case 0x23 -> { p += 17 + (long) i4(p + 12) * SIZE[u1(p + 16)]; }   // numbers point nowhere
                default -> throw new IllegalStateException("tag " + tag + " at " + start);
            }
        }
    }

    static void layout(Cls c) {
        if (c.at != null) return;
        List<Integer> at = new ArrayList<>();
        List<String> names = new ArrayList<>();
        int off = 0;
        boolean ref = false;
        for (Cls k = c; k != null; k = CLASSES.get(k.parent)) {
            ref |= k.name.equals("java.lang.ref.Reference");
            for (int i = 0; i < k.fields.length; i++) {
                if (k.types[i] == 2 && !IGNORED.contains(c.name) && !IGNORED.contains(k.fields[i]) && !(k.name.equals("java.lang.ref.Reference"))) {
                    at.add(off);
                    names.add(k.fields[i]);
                }
                off += SIZE[k.types[i]];
            }
        }
        c.at = at.stream().mapToInt(x -> x).toArray();
        c.names = names.toArray(String[]::new);
    }

    static int find(long id) { return id == 0 ? -1 : Arrays.binarySearch(ids, 0, count, id); }

    static void sort() {
        // Two arrays at once, 16 bits at a time
        long[] a = Arrays.copyOf(ids, count), b = Arrays.copyOf(offs, count), a2 = new long[count], b2 = new long[count];
        for (int shift = 0; shift < 48; shift += 16) {
            int[] n = new int[65537];
            for (int i = 0; i < count; i++) n[(int) (a[i] >>> shift & 65535) + 1]++;
            for (int i = 0; i < 65536; i++) n[i + 1] += n[i];
            for (int i = 0; i < count; i++) {
                int to = n[(int) (a[i] >>> shift & 65535)]++;
                a2[to] = a[i];
                b2[to] = b[i];
            }
            long[] t = a; a = a2; a2 = t;
            t = b; b = b2; b2 = t;
        }
        ids = a;
        offs = b;
    }

    static String nameOf(int i) {
        long p = offs[i];
        return switch (u1(p)) {
            case 0x20 -> "class " + CLASSES.get(ids[i]).name;
            case 0x21 -> CLASSES.get(id(p + 13)).name;
            default -> CLASSES.get(id(p + 17)).name;
        };
    }

    static String edge(int from, long to) {
        long p = offs[from];
        int tag = u1(p);
        if (tag == 0x22) return "[]";
        Cls c = CLASSES.get(tag == 0x20 ? ids[from] : id(p + 13));
        if (tag == 0x20) {
            for (int i = 0; i < c.values.length; i++) if (c.values[i] == to) return "." + c.statics[i];
            return ".?";
        }
        for (int i = 0; i < c.at.length; i++) if (id(p + 25 + c.at[i]) == to) return "." + c.names[i];
        return ".?";
    }

    public static void main(String[] args) throws Exception {
        IGNORED.addAll(Arrays.asList(args).subList(2, args.length));
        try (RandomAccessFile f = new RandomAccessFile(args[0], "r"); Arena arena = Arena.ofShared()) {
            m = f.getChannel().map(FileChannel.MapMode.READ_ONLY, 0, f.length(), arena);
            long p = 0;
            while (u1(p) != 0) p++;
            if (i4(p + 1) != 8) throw new IllegalStateException("ids of " + i4(p + 1) + " bytes");
            p += 13;
            List<long[]> parts = new ArrayList<>();
            for (long size = f.length(); p + 9 <= size; ) {
                int tag = u1(p);
                long len = i4(p + 5) & 0xFFFFFFFFL, body = p + 9;
                if (tag == 1) STRINGS.put(id(body), new String(m.asSlice(body + 8, len - 8).toArray(ValueLayout.JAVA_BYTE), StandardCharsets.UTF_8));
                else if (tag == 2) NAMES.put(id(body + 4), id(body + 16));
                else if (tag == 0x0C || tag == 0x1C) parts.add(new long[] { body, body + len });
                p = body + len;
            }
            for (long[] s : parts) segment(s[0], s[1]);
            sort();
            CLASSES.values().forEach(HeapWho::layout);
            System.out.println(count + " objects, " + ROOTS.size() + " roots");
            int[] parent = new int[count], queue = new int[count];
            Arrays.fill(parent, -2);
            int head = 0, tail = 0;
            for (long r : ROOTS.keySet()) {
                int i = find(r);
                if (i >= 0 && parent[i] == -2) { parent[i] = -1; queue[tail++] = i; }
            }
            while (head < tail) {
                int i = queue[head++];
                long o = offs[i];
                int tag = u1(o);
                if (tag == 0x20) {
                    for (long v : CLASSES.get(ids[i]).values) tail = visit(v, i, parent, queue, tail);
                } else if (tag == 0x21) {
                    for (int at : CLASSES.get(id(o + 13)).at) tail = visit(id(o + 25 + at), i, parent, queue, tail);
                } else {
                    for (int k = 0, n = i4(o + 13); k < n; k++) tail = visit(id(o + 25 + 8L * k), i, parent, queue, tail);
                }
            }
            Map<String, Integer> chains = new TreeMap<>();
            int all = 0, dead = 0;
            for (int i = 0; i < count; i++) {
                if (u1(offs[i]) == 0x20 || !nameOf(i).equals(args[1])) continue;
                all++;
                if (parent[i] == -2) { dead++; continue; }
                StringBuilder out = new StringBuilder(nameOf(i));
                int at = i;
                for (int step = 0; parent[at] >= 0 && step < 60; step++) {
                    int up = parent[at];
                    out.insert(0, nameOf(up) + edge(up, ids[at]) + "\n    ");
                    at = up;
                }
                chains.merge("[" + ROOTS.get(ids[at]) + "]\n    " + out, 1, Integer::sum);
            }
            System.out.println(all + " of " + args[1] + ", " + dead + " held by nobody");
            chains.forEach((c, n) -> System.out.println("\n" + n + " x " + c));
        }
    }

    static int visit(long id, int from, int[] parent, int[] queue, int tail) {
        int i = find(id);
        if (i < 0 || parent[i] != -2) return tail;
        parent[i] = from;
        queue[tail] = i;
        return tail + 1;
    }
}
