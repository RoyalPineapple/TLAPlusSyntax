// Parse each file in isolation. Keep syntax failures distinct from exceptions
// that indicate a broken input, environment or reference parser.
import java.io.ByteArrayOutputStream;
import java.io.PrintStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Base64;
import tla2sany.output.LogLevel;
import tla2sany.output.SimpleSanyOutput;
import tla2sany.parser.TLAplusParser;
import tlc2.tool.ConfigFileException;
import tlc2.tool.impl.ModelConfig;
import util.SimpleFilenameToStream;

import static java.nio.charset.StandardCharsets.UTF_8;

class Reference {
  public static void main(String[] args) throws Exception {
    for (String path : args) {
      byte[] input = Files.readAllBytes(Path.of(path));
      var bytes = new ByteArrayOutputStream();
      var log = new PrintStream(bytes, true, UTF_8);
      boolean accepted;
      if (path.endsWith(".cfg")) {
        try {
          new ModelConfig(path, new SimpleFilenameToStream()).parse();
          accepted = true;
        } catch (ConfigFileException | NumberFormatException rejection) {
          // ModelConfig.parseValue uses Integer.parseInt for numeral tokens.
          log.println(rejection.getMessage());
          accepted = false;
        }
      } else {
        var parser = new TLAplusParser(new SimpleSanyOutput(log, LogLevel.INFO), input);
        accepted = parser.parse();
      }
      System.out.println(path + "\t" + accepted + "\t" + Base64.getEncoder().encodeToString(bytes.toByteArray()));
    }
  }
}
