package lisp.intellij;

import com.intellij.lexer.LexerBase;
import com.intellij.psi.TokenType;
import com.intellij.psi.tree.IElementType;
import org.jetbrains.annotations.NotNull;
import org.jetbrains.annotations.Nullable;

/**
 * Splits Lisp-0 source into tokens, as interpreter/lexer.c does. It never fails: what the
 * interpreter rejects becomes a token that the parser and the annotator report. A string is one
 * token, from its opening quote to its closing one or to the end of the text, so the lexer needs
 * no state.
 */
public final class LispLexer extends LexerBase {
    private CharSequence buffer = "";
    private int end;
    private int tokenStart;
    private int tokenEnd;
    private IElementType tokenType;

    @Override
    public void start(@NotNull CharSequence buffer, int startOffset, int endOffset,
                      int initialState) {
        this.buffer = buffer;
        this.end = endOffset;
        this.tokenEnd = startOffset;
        advance();
    }

    @Override
    public int getState() {
        return 0;
    }

    @Override
    public @Nullable IElementType getTokenType() {
        return tokenType;
    }

    @Override
    public int getTokenStart() {
        return tokenStart;
    }

    @Override
    public int getTokenEnd() {
        return tokenEnd;
    }

    @Override
    public @NotNull CharSequence getBufferSequence() {
        return buffer;
    }

    @Override
    public int getBufferEnd() {
        return end;
    }

    @Override
    public void advance() {
        tokenStart = tokenEnd;
        if (tokenStart >= end) {
            tokenType = null;
            return;
        }
        char c = buffer.charAt(tokenStart);
        if (LispSyntax.isBlank(c)) {
            tokenEnd = scanWhile(tokenStart, true);
            tokenType = TokenType.WHITE_SPACE;
        } else if (c == ';') {
            tokenEnd = tokenStart;
            while (tokenEnd < end && buffer.charAt(tokenEnd) != '\n') {
                tokenEnd++;
            }
            tokenType = LispTokens.COMMENT;
        } else if (c == '(') {
            tokenEnd = tokenStart + 1;
            tokenType = LispTokens.OPEN;
        } else if (c == ')') {
            tokenEnd = tokenStart + 1;
            tokenType = LispTokens.CLOSE;
        } else if (c == '\'') {
            tokenEnd = tokenStart + 1;
            tokenType = LispTokens.QUOTE;
        } else if (c == '"') {
            tokenEnd = scanString();
            tokenType = LispTokens.STRING;
        } else if (LispSyntax.isSymbolChar(c)) {
            tokenEnd = scanWhile(tokenStart, false);
            tokenType = classify(buffer.subSequence(tokenStart, tokenEnd));
        } else {
            tokenEnd = tokenStart + 1;
            tokenType = TokenType.BAD_CHARACTER;
        }
    }

    private int scanWhile(int from, boolean blanks) {
        int i = from;
        while (i < end && (blanks ? LispSyntax.isBlank(buffer.charAt(i))
                                  : LispSyntax.isSymbolChar(buffer.charAt(i)))) {
            i++;
        }
        return i;
    }

    /** The end of the string that starts at the cursor: after its closing quote, or the text's. */
    private int scanString() {
        int i = tokenStart + 1;
        while (i < end) {
            char c = buffer.charAt(i);
            if (c == '"') {
                return i + 1;
            }
            i += c == '\\' ? 2 : 1;
        }
        return end;
    }

    private static IElementType classify(CharSequence word) {
        if (LispSyntax.looksLikeInteger(word)) {
            return LispTokens.INTEGER;
        }
        String text = word.toString();
        if (LispSyntax.SPECIAL_FORMS.contains(text)) {
            return LispTokens.SPECIAL_FORM;
        }
        if (LispSyntax.PRIMITIVES.contains(text)) {
            return LispTokens.PRIMITIVE;
        }
        if (LispSyntax.CONSTANTS.contains(text)) {
            return LispTokens.CONSTANT;
        }
        return LispTokens.SYMBOL;
    }
}
