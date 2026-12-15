// Prints how TLC's own configuration parser (tlc2.tool.impl.ModelConfig) reads
// each .cfg argument. This runs only the parser; no model is loaded or checked.
// Run with the pinned reference jar: java -cp tla2tools.jar TLCConfigProjection.java FILE...
// Output per file: "FILE <path>", then "REJECT" or sorted "<field> <value>" lines.
import java.io.PrintStream;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Enumeration;
import java.util.Hashtable;
import java.util.List;
import tlc2.tool.impl.ModelConfig;
import tlc2.util.Vect;
import util.SimpleFilenameToStream;

public class TLCConfigProjection {
  static String value(Object v) {
    return String.valueOf(v).replaceAll("\\s+", "");
  }

  static void names(List<String> lines, String field, Vect<?> values) {
    for (int i = 0; i < values.size(); i++) lines.add(field + " " + values.elementAt(i));
  }

  static void constants(List<String> lines, String prefix, Vect<?> constants) {
    for (int i = 0; i < constants.size(); i++) {
      Vect<?> line = (Vect<?>) constants.elementAt(i);
      StringBuilder entry = new StringBuilder(prefix + "constant " + line.elementAt(0));
      if (line.size() > 2) {
        entry.append("(");
        for (int j = 1; j < line.size() - 1; j++) entry.append(j > 1 ? "," : "").append(value(line.elementAt(j)));
        entry.append(")");
      }
      entry.append(" = ").append(value(line.elementAt(line.size() - 1)));
      lines.add(entry.toString());
    }
  }

  public static void main(String[] args) throws Exception {
    PrintStream out = new PrintStream(new java.io.FileOutputStream(java.io.FileDescriptor.out), false, "UTF-8");
    PrintStream quiet = new PrintStream(java.io.OutputStream.nullOutputStream());
    PrintStream originalOut = System.out, originalErr = System.err;
    for (String path : args) {
      out.println("FILE " + path);
      List<String> lines = new ArrayList<>();
      System.setOut(quiet);
      System.setErr(quiet);
      try {
        ModelConfig config = new ModelConfig(path, new SimpleFilenameToStream());
        config.parse();
        if (config.getInit().length() > 0) lines.add("INIT " + config.getInit());
        if (config.getNext().length() > 0) lines.add("NEXT " + config.getNext());
        if (config.getSpec().length() > 0) lines.add("SPECIFICATION " + config.getSpec());
        if (config.getView().length() > 0) lines.add("VIEW " + config.getView());
        if (config.getSymmetry().length() > 0) lines.add("SYMMETRY " + config.getSymmetry());
        names(lines, "INVARIANT", config.getInvariants());
        names(lines, "PROPERTY", config.getProperties());
        names(lines, "CONSTRAINT", config.getConstraints());
        names(lines, "ACTION_CONSTRAINT", config.getActionConstraints());
        lines.add("CHECK_DEADLOCK " + config.getCheckDeadlock());
        constants(lines, "", config.getConstants());
        Hashtable<?, ?> modConstants = config.getModConstants();
        for (Object module : modConstants.keySet()) constants(lines, "[" + module + "] ", (Vect<?>) modConstants.get(module));
        Hashtable<String, String> overrides = config.getOverrides();
        for (String name : overrides.keySet()) lines.add("override " + name + " <- " + overrides.get(name));
        Hashtable<?, ?> modOverrides = config.getModOverrides();
        for (Object module : modOverrides.keySet()) {
          Hashtable<?, ?> defs = (Hashtable<?, ?>) modOverrides.get(module);
          for (Object name : defs.keySet()) lines.add("override " + name + " <-[" + module + "] " + defs.get(name));
        }
      } catch (Throwable error) {
        lines = null;
      } finally {
        System.setOut(originalOut);
        System.setErr(originalErr);
      }
      if (lines == null) {
        out.println("REJECT");
        continue;
      }
      Collections.sort(lines);
      for (String line : lines) out.println(line);
    }
    out.flush();
  }
}
