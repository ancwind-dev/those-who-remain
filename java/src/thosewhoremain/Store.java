package thosewhoremain;

import java.io.IOException;
import java.nio.BufferOverflowException;
import java.nio.ByteBuffer;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.util.function.Supplier;
import java.util.zip.CRC32;
import se.krka.kahlua.vm.KahluaTable;

/**
 * The file with our NPCs, in the folder of the save. One record each: a Lua table (what it knows, its orders) and the
 * body as bytes. The body does not go into the table, because the game writes the length of a string in two bytes and
 * a full backpack is longer than that. The file before this one stays as .bak, for the day the game dies while writing.
 */
final class Store {
    static final String FILE = "thosewhoremain.bin";
    static final String BODY = "body";

    private static final int MAGIC = 0x54575231;   // TWR1
    private static final int FORMAT = 1;
    private static final int MAX_BYTES = 256 << 20;

    interface Writer {
        void to(ByteBuffer buffer) throws IOException;
    }

    /** What was read: the records as a Lua list, and what went wrong, "" for nothing. */
    record Found(KahluaTable records, int count, String trouble) {}

    private static ByteBuffer scratch = ByteBuffer.allocate(128 << 10);

    private Store() {}

    /** What the writer writes, however long: with a larger buffer again while it does not fit. */
    static byte[] bytes(Writer writer) throws IOException {
        while (true) {
            scratch.clear();
            try {
                writer.to(scratch);
                byte[] out = new byte[scratch.position()];
                System.arraycopy(scratch.array(), 0, out, 0, out.length);
                return out;
            } catch (BufferOverflowException e) {
                if (scratch.capacity() >= MAX_BYTES) throw new IOException("more than " + MAX_BYTES + " bytes", e);
                scratch = ByteBuffer.allocate(scratch.capacity() * 2);
            }
        }
    }

    static byte[] encode(KahluaTable records, int world) throws IOException {
        int count = records.len();
        byte[][] tables = new byte[count][];
        Packed[] bodies = new Packed[count];
        int size = 4 * 4 + 8;
        for (int i = 0; i < count; i++) {
            KahluaTable record = (KahluaTable) records.rawget(i + 1);
            if (!(record.rawget(BODY) instanceof Packed body)) throw new IOException("record " + (i + 1) + " has no body");
            bodies[i] = body;
            tables[i] = bytes(record::save);   // skips what is not text, number, boolean or table: the body
            size += 3 * 4 + tables[i].length + body.bytes.length;
        }
        ByteBuffer out = ByteBuffer.allocate(size);
        out.putInt(MAGIC).putInt(FORMAT).putInt(world).putInt(count);
        for (int i = 0; i < count; i++) {
            out.putInt(tables[i].length).put(tables[i]);
            out.putInt(bodies[i].world).putInt(bodies[i].bytes.length).put(bodies[i].bytes);
        }
        out.putLong(sum(out.array(), out.position()));
        return out.array();
    }

    private static long sum(byte[] bytes, int length) {
        CRC32 crc = new CRC32();
        crc.update(bytes, 0, length);
        return crc.getValue();
    }

    static Found decode(byte[] bytes, Supplier<KahluaTable> tables) throws IOException {
        if (bytes.length < 4 * 4 + 8) throw new IOException("only " + bytes.length + " bytes");
        ByteBuffer in = ByteBuffer.wrap(bytes);
        if (in.getInt() != MAGIC) throw new IOException("not our file");
        int format = in.getInt();
        if (format != FORMAT) throw new IOException("format " + format + ", this version of the mod reads " + FORMAT);
        if (in.getLong(bytes.length - 8) != sum(bytes, bytes.length - 8)) throw new IOException("damaged: wrong checksum");
        int world = in.getInt();
        int count = in.getInt();
        KahluaTable records = tables.get();
        int read = 0;
        String trouble = "";
        for (int i = 0; i < count; i++) {
            byte[] table = new byte[in.getInt()];
            in.get(table);
            int bodyWorld = in.getInt();
            byte[] body = new byte[in.getInt()];
            in.get(body);
            try {
                KahluaTable record = tables.get();
                record.load(ByteBuffer.wrap(table), world);
                record.rawset(BODY, new Packed(body, bodyWorld));
                records.rawset(++read, record);
            } catch (Exception e) {   // the others are still good
                trouble = "record " + (i + 1) + " cannot be read: " + e;
            }
        }
        return new Found(records, read, trouble);
    }

    /** Never a moment without a whole file: a new one is written beside, then they change places. */
    static void write(Path folder, byte[] bytes) throws IOException {
        Path file = folder.resolve(FILE);
        Path fresh = folder.resolve(FILE + ".tmp");
        Files.write(fresh, bytes);
        if (Files.exists(file)) Files.move(file, folder.resolve(FILE + ".bak"), StandardCopyOption.REPLACE_EXISTING);
        Files.move(fresh, file, StandardCopyOption.REPLACE_EXISTING);
    }

    /** The NPCs of that save, or null when it has none. What cannot be read is put aside, not overwritten. */
    static Found read(Path folder, Supplier<KahluaTable> tables) throws IOException {
        Path file = folder.resolve(FILE);
        Path before = folder.resolve(FILE + ".bak");
        String trouble = "";
        for (Path path : new Path[] {file, before}) {
            if (!Files.exists(path)) continue;
            try {
                Found found = decode(Files.readAllBytes(path), tables);
                String said = found.trouble.isEmpty() ? trouble : trouble + (trouble.isEmpty() ? "" : "; ") + found.trouble;
                if (!found.trouble.isEmpty()) aside(folder, path, true);
                if (path.equals(before)) said = (said.isEmpty() ? "the last file is missing" : said) + "; the one before it is used";
                return new Found(found.records, found.count, said);
            } catch (Exception e) {
                trouble += (trouble.isEmpty() ? "" : "; ") + path.getFileName() + ": " + e.getMessage()
                    + ", kept as " + aside(folder, path, false).getFileName();
            }
        }
        return trouble.isEmpty() ? null : new Found(tables.get(), 0, trouble);
    }

    private static Path aside(Path folder, Path path, boolean copy) throws IOException {
        Path bad = folder.resolve(path.getFileName() + ".bad-" + System.currentTimeMillis());
        if (copy) Files.copy(path, bad);
        else Files.move(path, bad);
        return bad;
    }
}
