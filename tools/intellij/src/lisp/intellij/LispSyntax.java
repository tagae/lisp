package lisp.intellij;

import com.intellij.psi.tree.IElementType;
import java.util.Set;

/**
 * What the lexer of the interpreter decides about the text of a token (see interpreter/lexer.c and
 * interpreter/lexer.h, which this follows rule by rule), and the messages that it gives.
 */
public final class LispSyntax {
    /** Fixnums are 61-bit signed integers. */
    private static final long FIXNUM_MAX = (1L << 60) - 1;

    public static final Set<String> SPECIAL_FORMS =
            Set.of("quote", "if", "fn", "def", "set!", "do", "let", "cond", "and", "or");

    /** The primitives of the interpreter, and the compile-only ones that only the runtime uses. */
    public static final Set<String> PRIMITIVES = Set.of(
            "pair", "first", "rest", "pair?", "identical?", "symbol?", "string?", "bytes?",
            "vector?", "integer?", "+", "-", "*", "quotient", "remainder", "<", "bit-and",
            "bit-or", "shift-left", "shift-right", "string-length", "string-byte",
            "bytes->string", "bytes", "bytes-length", "bytes-get", "bytes-set!", "vector",
            "vector-length", "vector-get", "vector-set!", "symbol", "symbol-name", "read-file",
            "write-file", "write", "arguments", "exit", "syscall", "load-word", "load-byte",
            "address-of", "make-symbol", "argument-count", "argument-vector");

    public static final Set<String> CONSTANTS = Set.of("t", "nil");

    private LispSyntax() {}

    public static boolean isBlank(char c) {
        return c == ' ' || c == '\t' || c == '\n' || c == '\r';
    }

    private static boolean isDigit(char c) {
        return c >= '0' && c <= '9';
    }

    /** The alphabet of symbols: letters, digits and {@code - ? ! * + / < > = .}. */
    public static boolean isSymbolChar(char c) {
        if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || isDigit(c)) {
            return true;
        }
        return "-?!*+/<>=.".indexOf(c) >= 0;
    }

    /** Does the word start like an integer: an optional sign, then a digit? */
    public static boolean looksLikeInteger(CharSequence word) {
        int i = 0;
        if (word.length() > 0 && (word.charAt(0) == '+' || word.charAt(0) == '-')) {
            i++;
        }
        return i < word.length() && isDigit(word.charAt(i));
    }

    /** Anywhere in the source, a byte is printable ASCII, a tab, a line feed or a CR. */
    public static boolean isAllowed(char c) {
        return (c >= ' ' && c <= '~') || c == '\t' || c == '\n' || c == '\r';
    }

    /** What is wrong with a token, and where: the offsets are within its text. */
    public record Problem(int offset, int length, String message) {}

    /** What is wrong with a token of the given kind, or null. */
    public static Problem problem(IElementType type, CharSequence text) {
        if (type == LispTokens.INTEGER) {
            return integerProblem(text);
        } else if (type == LispTokens.STRING) {
            return stringProblem(text);
        } else if (type == LispTokens.COMMENT) {
            return commentProblem(text);
        }
        return null;
    }

    /** The message for a character that is not allowed where it is. */
    public static String characterError(char c) {
        return c > 127 ? "non-ASCII byte" : "bad character";
    }

    /** What is wrong with the text of a comment: the first character that is not allowed. */
    private static Problem commentProblem(CharSequence text) {
        for (int i = 0; i < text.length(); i++) {
            if (!isAllowed(text.charAt(i))) {
                return new Problem(i, 1, characterError(text.charAt(i)));
            }
        }
        return null;
    }

    private static int digitValue(char c) {
        if (isDigit(c)) {
            return c - '0';
        }
        if (c >= 'a' && c <= 'f') {
            return c - 'a' + 10;
        }
        if (c >= 'A' && c <= 'F') {
            return c - 'A' + 10;
        }
        return -1;
    }

    /** What is wrong with a word that looks like an integer. Malformed wins over out of range. */
    private static Problem integerProblem(CharSequence word) {
        String message = integerError(word);
        return message == null ? null : new Problem(0, word.length(), message);
    }

    private static String integerError(CharSequence word) {
        int i = 0;
        boolean negative = false;
        if (word.charAt(0) == '+' || word.charAt(0) == '-') {
            negative = word.charAt(0) == '-';
            i++;
        }
        long base = 10;
        if (word.length() - i > 1 && word.charAt(i) == '0' && word.charAt(i + 1) == 'x') {
            base = 16;
            i += 2;
        }
        if (i == word.length()) {
            return "bad integer";
        }
        long limit = FIXNUM_MAX + (negative ? 1 : 0);
        long magnitude = 0;
        boolean overflow = false;
        for (; i < word.length(); i++) {
            int digit = digitValue(word.charAt(i));
            if (digit < 0 || digit >= base) {
                return "bad integer";
            }
            if (magnitude > (limit - digit) / base) {
                overflow = true;
            } else {
                magnitude = magnitude * base + digit;
            }
        }
        return overflow ? "integer out of range" : null;
    }

    /**
     * What is wrong with the text of a string, from its opening quote on: what the interpreter's
     * lexer meets first, reading it from the start.
     */
    private static Problem stringProblem(CharSequence text) {
        int i = 1;
        while (i < text.length()) {
            char c = text.charAt(i);
            if (!isAllowed(c)) {
                return new Problem(i, 1, characterError(c));
            }
            if (c == '"') {
                return i == text.length() - 1 ? null : new Problem(0, 1, "unterminated string");
            }
            if (c == '\\') {
                i++;
                if (i == text.length()) {
                    break;
                }
                char escaped = text.charAt(i);
                if (!isAllowed(escaped)) {
                    return new Problem(i, 1, characterError(escaped));
                }
                if ("n\\\"".indexOf(escaped) < 0) {
                    return new Problem(i - 1, 2, "bad escape");
                }
            }
            i++;
        }
        return new Problem(0, 1, "unterminated string");
    }
}
