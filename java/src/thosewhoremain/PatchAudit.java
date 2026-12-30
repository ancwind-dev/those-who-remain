package thosewhoremain;

import java.io.File;
import java.io.InputStream;
import java.lang.classfile.ClassFile;
import java.lang.classfile.ClassModel;
import java.lang.classfile.CodeElement;
import java.lang.classfile.CodeModel;
import java.lang.classfile.MethodModel;
import java.lang.classfile.instruction.FieldInstruction;
import java.lang.classfile.instruction.InvokeDynamicInstruction;
import java.lang.classfile.instruction.InvokeInstruction;
import java.lang.invoke.MethodType;
import java.lang.reflect.Constructor;
import java.lang.reflect.Field;
import java.lang.reflect.Method;
import java.lang.reflect.Modifier;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Enumeration;
import java.util.List;
import java.util.jar.JarEntry;
import java.util.jar.JarFile;
import me.zed_0xff.zombie_buddy.Patch;

/**
 * Checks every @Patch class in this jar against the game it runs in. Same code at build time (java\build.ps1 runs
 * main) and at start (Main), so a release cannot pass the build and then quietly fail in game.
 *
 * Per patch: the target class and method exist in this game build; PZ_Optimization does not edit that method
 * (its mod-compat scan would switch off its own optimization there, costing the player fps);
 * and the advice only touches public members of public classes of ours. ZombieBuddy copies the advice into the game
 * class, so a package-private call there is an IllegalAccessError in the middle of a frame (the crash of 2026-12-17).
 */
public final class PatchAudit {
    private static final String PACKAGE = "thosewhoremain";

    /** One patch and what is wrong with it; problem is null when it is fine. */
    public record Entry(String patchClass, String target, String problem) {}

    private PatchAudit() {}

    public static List<Entry> run(Path gameDir, PzOpt pzopt, ClassLoader loader) {
        List<Entry> out = new ArrayList<>();
        for (Class<?> cls : patchClasses(loader)) {
            Patch ann = cls.getAnnotation(Patch.class);
            String target = ann.className() + "." + ann.methodName();
            String problem = checkTarget(ann.className(), ann.methodName(), loader);
            if (problem == null) problem = checkAdviceAccess(cls, loader);
            if (problem == null) {
                String keys = pzopt.editedMethods.get(PzOpt.key(ann.className(), ann.methodName()));
                if (keys != null) {
                    problem = "PZ_Optimization edits this method; patching it switches off its optimization"
                        + (keys.isEmpty() ? "" : " (" + keys + ")");
                }
            }
            out.add(new Entry(cls.getSimpleName(), target, problem));
        }
        return out;
    }

    private static String checkTarget(String className, String methodName, ClassLoader loader) {
        Class<?> target;
        try {
            target = Class.forName(className, false, loader);
        } catch (Throwable t) {
            return "class not found in this game build";
        }
        try {
            for (Method m : target.getDeclaredMethods()) {
                if (m.getName().equals(methodName)) return null;
            }
        } catch (Throwable t) {
            return "cannot read the methods of " + className + ": " + t;
        }
        return "method not found in this game build";
    }

    /** What the advice code reaches that the game class it is copied into could not: null when all is public. */
    static String checkAdviceAccess(Class<?> patch, ClassLoader loader) {
        ClassModel model;
        try (InputStream in = patch.getResourceAsStream(patch.getSimpleName() + ".class")) {
            if (in == null) return "cannot read its own class file";
            model = ClassFile.of().parse(in.readAllBytes());
        } catch (Throwable t) {
            return "cannot read its own class file: " + t;
        }
        for (MethodModel method : model.methods()) {
            String name = method.methodName().stringValue();
            if (name.equals("<init>") || name.equals("<clinit>")) continue;
            CodeModel code = method.code().orElse(null);
            if (code == null) continue;
            for (CodeElement e : code) {
                String problem = null;
                if (e instanceof InvokeInstruction ii) {
                    problem = reach(ii.owner().asInternalName(), ii.name().stringValue(),
                        ii.typeSymbol().descriptorString(), loader);
                } else if (e instanceof FieldInstruction fi) {
                    problem = reach(fi.owner().asInternalName(), fi.name().stringValue(), null, loader);
                } else if (e instanceof InvokeDynamicInstruction) {
                    problem = "a lambda or string concatenation (invokedynamic): keep advice to plain calls";
                }
                if (problem != null) return "advice " + name + ": " + problem;
            }
        }
        return null;
    }

    /** Our class / member reached from inlined advice must be public; game and JDK members are the game's business. */
    private static String reach(String owner, String member, String descriptor, ClassLoader loader) {
        if (!owner.startsWith(PACKAGE + "/")) return null;
        String what = owner.replace('/', '.') + "." + member;
        try {
            Class<?> cls = Class.forName(owner.replace('/', '.'), false, loader);
            if (!Modifier.isPublic(cls.getModifiers())) return what + ": class is not public";
            int mods = descriptor == null ? field(cls, member) : method(cls, member, descriptor);
            if (mods == -1) return what + ": not found";
            if (!Modifier.isPublic(mods)) return what + " is not public";
            return null;
        } catch (Throwable t) {
            return what + ": " + t;
        }
    }

    private static int field(Class<?> cls, String name) {
        for (Class<?> c = cls; c != null; c = c.getSuperclass()) {
            for (Field f : c.getDeclaredFields()) if (f.getName().equals(name)) return f.getModifiers();
        }
        return -1;
    }

    private static int method(Class<?> cls, String name, String descriptor) {
        if (name.equals("<init>")) {
            for (Constructor<?> c : cls.getDeclaredConstructors()) {
                if (MethodType.methodType(void.class, c.getParameterTypes()).toMethodDescriptorString().equals(descriptor)) {
                    return c.getModifiers();
                }
            }
            return -1;
        }
        for (Class<?> c = cls; c != null; c = c.getSuperclass()) {
            for (Method m : c.getDeclaredMethods()) {
                if (m.getName().equals(name) && MethodType.methodType(m.getReturnType(), m.getParameterTypes())
                    .toMethodDescriptorString().equals(descriptor)) return m.getModifiers();
            }
        }
        return -1;
    }

    /** The @Patch classes in this jar: ZombieBuddy 2.3.4 applies those directly in package thosewhoremain only. */
    static List<Class<?>> patchClasses(ClassLoader loader) {
        List<Class<?>> out = new ArrayList<>();
        File jar;
        try {
            jar = new File(PatchAudit.class.getProtectionDomain().getCodeSource().getLocation().toURI());
        } catch (Exception e) {
            Log.warn("cannot locate the mod jar: " + e);
            return out;
        }
        if (!jar.isFile()) return out; // classes folder: a dev run, nothing to audit
        try (JarFile jf = new JarFile(jar)) {
            Enumeration<JarEntry> entries = jf.entries();
            while (entries.hasMoreElements()) {
                String name = entries.nextElement().getName();
                if (!name.startsWith(PACKAGE + "/") || !name.endsWith(".class")) continue;
                String binary = name.substring(0, name.length() - 6);
                if (binary.indexOf('/', PACKAGE.length() + 1) >= 0) continue; // a subpackage
                Class<?> cls = Class.forName(binary.replace('/', '.'), false, loader);
                if (cls.isAnnotationPresent(Patch.class)) out.add(cls);
            }
        } catch (Throwable t) {
            Log.warn("cannot list the patches in " + jar + ": " + t);
        }
        return out;
    }

    /** Build-time check: java -cp projectzomboid.jar;ZombieBuddy.jar;ThoseWhoRemain.jar thosewhoremain.PatchAudit [game folder] */
    public static void main(String[] args) {
        Path gameDir = Path.of(args.length > 0 ? args[0] : ".");
        Path fallback = args.length > 1 ? Path.of(args[1]) : null;
        ClassLoader loader = PatchAudit.class.getClassLoader();
        PzOpt pzopt = PzOpt.detect(gameDir, loader, fallback);
        if (pzopt.installed) {
            System.out.println("PZ_Optimization: installed, revision " + pzopt.revision + ", "
                + pzopt.editedMethods.size() + " edited methods");
        } else if (!pzopt.editedMethods.isEmpty()) {
            System.out.println("PZ_Optimization: not installed; checking against " + fallback + " ("
                + pzopt.editedMethods.size() + " edited methods)");
        } else {
            System.out.println("PZ_Optimization: not installed and no snapshot list (edited-method check skipped)");
        }
        List<Entry> entries = run(gameDir, pzopt, loader);
        int bad = 0;
        for (Entry e : entries) {
            System.out.println((e.problem() == null ? "  ok    " : "  FAIL  ") + e.target() + "  (" + e.patchClass() + ")"
                + (e.problem() == null ? "" : ": " + e.problem()));
            if (e.problem() != null) bad++;
        }
        System.out.println(entries.size() + " patch(es), " + bad + " problem(s)");
        if (entries.isEmpty()) {
            System.out.println("no @Patch classes found: is the jar on the classpath?");
            System.exit(1);
        }
        System.exit(bad == 0 ? 0 : 1);
    }
}
