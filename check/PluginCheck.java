// The checks of the IntelliJ plugin that need no IDE window: its lexer and parser, run on their own
// against what the compiler does (see check/intellij, which builds the plugin and runs this).
//
// - The tokens of a few sources are as expected, and a lexer that starts in the middle of a source
//   finds the same tokens as one that starts at its start.
// - Every source of check/errors.table and check/compiler-errors.table that the reader of the
//   compiler rejects, with status 10 to 16, gets the error of that status, and no other source of
//   the tables gets any.
// - Every .lisp file of the repository gets none.
// - Every class that plugin.xml names exists.
//
// Usage: java -cp CLASSES:IDE/lib/* check/PluginCheck.java ROOT

import com.intellij.lang.ASTNode;
import com.intellij.lang.ParserDefinition;
import com.intellij.lang.PsiBuilder;
import com.intellij.lang.PsiBuilderFactory;
import com.intellij.lang.impl.PsiBuilderFactoryImpl;
import com.intellij.mock.MockApplication;
import com.intellij.openapi.Disposable;
import com.intellij.openapi.util.Disposer;
import com.intellij.psi.PsiErrorElement;
import com.intellij.psi.TokenType;
import com.intellij.psi.tree.IElementType;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import java.util.stream.Stream;
import lisp.intellij.LispLexer;
import lisp.intellij.LispParser;
import lisp.intellij.LispParserDefinition;
import lisp.intellij.LispSyntax;
import lisp.intellij.LispTokens;

public class PluginCheck {
    private static boolean failed;

    private static void fail(String message) {
        System.out.println(message);
        failed = true;
    }

    private static List<String> tokens(String source, int from) {
        List<String> tokens = new ArrayList<>();
        LispLexer lexer = new LispLexer();
        lexer.start(source, from, source.length(), 0);
        for (; lexer.getTokenType() != null; lexer.advance()) {
            tokens.add(lexer.getTokenType() + "[" + lexer.getTokenText() + "]");
        }
        return tokens;
    }

    /** The errors in a source: those of its tokens, and those of the tree that is built of it. */
    private static List<String> errors(String source) {
        List<String> errors = new ArrayList<>();
        LispLexer lexer = new LispLexer();
        lexer.start(source);
        for (; lexer.getTokenType() != null; lexer.advance()) {
            LispSyntax.Problem problem =
                    LispSyntax.problem(lexer.getTokenType(), lexer.getTokenText());
            if (problem != null) {
                errors.add(problem.message());
            }
        }
        ParserDefinition definition = new LispParserDefinition();
        PsiBuilder builder =
                PsiBuilderFactory.getInstance().createBuilder(definition, new LispLexer(), source);
        collectErrors(new LispParser().parse(LispTokens.FILE, builder), errors);
        return errors;
    }

    private static void collectErrors(ASTNode node, List<String> errors) {
        if (node.getElementType() == TokenType.ERROR_ELEMENT) {
            errors.add(((PsiErrorElement) node).getErrorDescription());
        }
        for (ASTNode child = node.getFirstChildNode(); child != null; child = child.getTreeNext()) {
            collectErrors(child, errors);
        }
    }

    private static void checkTokens(String source, String... expected) {
        List<String> actual = tokens(source, 0);
        if (!actual.equals(List.of(expected))) {
            fail("tokens of " + source + ": " + actual);
        }
        // A lexer that is restarted at any token must find the tokens that follow it.
        LispLexer lexer = new LispLexer();
        lexer.start(source);
        for (int i = 0; lexer.getTokenType() != null; lexer.advance(), i++) {
            if (!tokens(source, lexer.getTokenStart()).equals(actual.subList(i, actual.size()))) {
                fail("tokens of " + source + " from " + lexer.getTokenStart());
            }
        }
    }

    private static void checkError(String source, String... expected) {
        List<String> actual = errors(source);
        if (!actual.containsAll(List.of(expected)) || (expected.length == 0 && !actual.isEmpty())) {
            fail("errors of " + source.replace("\n", "\\n") + ": " + actual);
        }
    }

    private static String expectedError(int status) {
        return switch (status) {
            case 10 -> "non-ASCII byte";
            case 11 -> "bad character";
            case 12 -> "bad escape";
            case 13 -> "unterminated string";
            case 14 -> "bad integer";
            case 15 -> "integer out of range";
            default -> null;
        };
    }

    private static void checkTable(Path root) throws IOException {
        List<String> lines = new ArrayList<>();
        for (String table : List.of("check/errors.table", "check/compiler-errors.table")) {
            lines.addAll(Files.readAllLines(root.resolve(table)));
        }
        for (String line : lines) {
            int blank = line.indexOf(' ');
            int status = Integer.parseInt(line.substring(0, blank));
            String source = line.substring(blank + 1);
            List<String> actual = errors(source);
            if (status < 10 || status > 16) {
                if (!actual.isEmpty()) {
                    fail("errors of " + source + ": " + actual);
                }
            } else if (status == 16) {
                if (!(actual.contains("unmatched )") || actual.contains("expected )")
                        || actual.contains("expected a form after '"))) {
                    fail("errors of " + source + ": " + actual);
                }
            } else if (!actual.contains(expectedError(status))) {
                fail("errors of " + source + ": " + actual);
            }
        }
    }

    private static void checkCorpus(Path root) throws IOException {
        try (Stream<Path> files = Files.walk(root)) {
            for (Path file : files.filter(p -> p.toString().endsWith(".lisp"))
                    .filter(p -> !root.relativize(p).startsWith("build"))
                    .filter(p -> !root.relativize(p).startsWith(".git")).toList()) {
                List<String> actual = errors(Files.readString(file, StandardCharsets.UTF_8));
                if (!actual.isEmpty()) {
                    fail(root.relativize(file) + ": " + actual);
                }
            }
        }
    }

    private static void checkDescriptor(Path root) throws IOException {
        String descriptor =
                Files.readString(root.resolve("tools/intellij/resources/META-INF/plugin.xml"));
        Matcher classes =
                Pattern.compile("(?:implementationClass|className|implementation)=\"([^\"]+)\"")
                        .matcher(descriptor);
        int count = 0;
        while (classes.find()) {
            count++;
            try {
                Class.forName(classes.group(1), false, PluginCheck.class.getClassLoader());
            } catch (ClassNotFoundException e) {
                fail("plugin.xml: no class " + classes.group(1));
            }
        }
        if (count == 0) {
            fail("plugin.xml: names no class");
        }
    }

    public static void main(String[] args) throws IOException {
        Disposable disposable = Disposer.newDisposable();
        MockApplication application = MockApplication.setUp(disposable);
        application.registerService(PsiBuilderFactory.class, new PsiBuilderFactoryImpl());

        checkTokens("a'b", "SYMBOL[a]", "QUOTE[']", "SYMBOL[b]");
        checkTokens("(if t nil)", "OPEN[(]", "SPECIAL_FORM[if]", "WHITE_SPACE[ ]", "CONSTANT[t]",
                "WHITE_SPACE[ ]", "CONSTANT[nil]", "CLOSE[)]");
        checkTokens("bytes->string -", "PRIMITIVE[bytes->string]", "WHITE_SPACE[ ]",
                "PRIMITIVE[-]");
        checkTokens("-1 +x -x 0x1F", "INTEGER[-1]", "WHITE_SPACE[ ]", "SYMBOL[+x]",
                "WHITE_SPACE[ ]", "SYMBOL[-x]", "WHITE_SPACE[ ]", "INTEGER[0x1F]");
        checkTokens("; a ( \"\n\"a\nb\\\"\" []", "COMMENT[; a ( \"]", "WHITE_SPACE[\n]",
                "STRING[\"a\nb\\\"\"]", "WHITE_SPACE[ ]", "BAD_CHARACTER[[]", "BAD_CHARACTER[]]");

        checkError("(a b)");
        checkError("\"a\tb\\n\\\\\\\"\r\n\"; tab and CR are allowed\r\n");
        checkError("; é", "non-ASCII byte");
        checkError("\"é\"", "non-ASCII byte");
        checkError("é", "non-ASCII byte");
        checkError("; \u0001", "bad character");
        checkError("\"\u007f\"", "bad character");
        checkError("\"a\\q\"", "bad escape");
        checkError("\"a\\", "unterminated string");
        checkError("0x7FFFFFFFFFFFFFF -0x1000000000000000");
        checkError("0x1000000000000000", "integer out of range");
        checkError("(a", "expected )");
        checkError("(a))", "unmatched )");
        checkError("'", "expected a form after '");
        checkError("''a");
        checkError("(' )", "expected a form after '");

        Path root = Path.of(args[0]);
        checkTable(root);
        checkCorpus(root);
        checkDescriptor(root);

        Disposer.dispose(disposable);
        if (failed) {
            System.exit(1);
        }
    }
}
