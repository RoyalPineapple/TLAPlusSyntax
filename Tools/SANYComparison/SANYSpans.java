// Prints SANY's concrete syntax tree spans for each TLA+ file argument.
// Run with the pinned reference jar: java -cp tla2tools.jar SANYSpans.java FILE...
// Output per file: "FILE <path>", then "REJECT" or one "N <kind> <line> <col> <endLine> <endCol>"
// line per internal node. Positions are SANY's 1-based lines and JavaCC columns
// (UTF-16 code units, tab stops every 8 columns); end positions name the last character.
import java.io.FileInputStream;
import java.io.InputStream;
import java.io.PrintStream;
import java.util.ArrayDeque;
import tla2sany.parser.SyntaxTreeNode;
import tla2sany.parser.TLAplusParser;
import tla2sany.st.Location;
import tla2sany.st.TreeNode;

public class SANYSpans {
  public static void main(String[] args) throws Exception {
    PrintStream out = new PrintStream(new java.io.FileOutputStream(java.io.FileDescriptor.out), false, "UTF-8");
    PrintStream quiet = new PrintStream(java.io.OutputStream.nullOutputStream());
    PrintStream originalOut = System.out;
    PrintStream originalErr = System.err;
    // SANY releases up to 1.7 load the built-in operator table from a
    // configuration class before any parse; later ones initialize it statically.
    try {
      Class.forName("tla2sany.configuration.Configuration")
          .getMethod("load", tla2sany.semantic.Errors.class)
          .invoke(null, new tla2sany.semantic.Errors());
    } catch (ClassNotFoundException absent) {
    }
    for (String path : args) {
      out.println("FILE " + path);
      boolean ok;
      TLAplusParser parser;
      System.setOut(quiet);
      System.setErr(quiet);
      try (InputStream input = new FileInputStream(path)) {
        parser = new TLAplusParser(input, "UTF-8");
        ok = parser.parse();
      } catch (Throwable error) {
        ok = false;
        parser = null;
      } finally {
        System.setOut(originalOut);
        System.setErr(originalErr);
      }
      if (!ok) {
        out.println("REJECT");
        continue;
      }
      ArrayDeque<TreeNode> pending = new ArrayDeque<>();
      pending.push(parser.rootNode());
      while (!pending.isEmpty()) {
        TreeNode node = pending.pop();
        TreeNode[] heirs = node.heirs();
        if (heirs == null || heirs.length == 0) continue;
        Location location = ((SyntaxTreeNode) node).getLocation();
        int bl = location.beginLine(), bc = location.beginColumn();
        int el = location.endLine(), ec = location.endColumn();
        if (bl > 0 && (bl < el || (bl == el && bc <= ec))) {
          out.println("N " + node.getKind() + " " + bl + " " + bc + " " + el + " " + ec);
        }
        for (TreeNode heir : heirs) if (heir != null) pending.push(heir);
      }
    }
    out.flush();
  }
}
