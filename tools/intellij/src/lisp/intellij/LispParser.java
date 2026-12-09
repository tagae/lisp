package lisp.intellij;

import com.intellij.lang.ASTNode;
import com.intellij.lang.PsiBuilder;
import com.intellij.lang.PsiParser;
import com.intellij.psi.TokenType;
import com.intellij.psi.tree.IElementType;
import org.jetbrains.annotations.NotNull;

/**
 * Builds the tree of a file: lists, and quotes with what they quote, around the atoms. It
 * reports what the reader of the interpreter reports as an unbalanced form (an unclosed list, a
 * stray {@code )}, a lone quote) and a character that is not part of the language.
 */
public final class LispParser implements PsiParser {
    @Override
    public @NotNull ASTNode parse(@NotNull IElementType root, @NotNull PsiBuilder builder) {
        PsiBuilder.Marker file = builder.mark();
        while (!builder.eof()) {
            if (builder.getTokenType() == LispTokens.CLOSE) {
                PsiBuilder.Marker stray = builder.mark();
                builder.advanceLexer();
                stray.error("unmatched )");
            } else {
                form(builder);
            }
        }
        file.done(root);
        return builder.getTreeBuilt();
    }

    /** Parses what is at the cursor, which is not a closing parenthesis, and is not the end. */
    private static void form(PsiBuilder builder) {
        IElementType type = builder.getTokenType();
        if (type == LispTokens.OPEN) {
            list(builder);
        } else if (type == LispTokens.QUOTE) {
            quoted(builder);
        } else if (type == TokenType.BAD_CHARACTER) {
            PsiBuilder.Marker bad = builder.mark();
            char c = builder.getTokenText().charAt(0);
            builder.advanceLexer();
            bad.error(LispSyntax.characterError(c));
        } else {
            builder.advanceLexer();
        }
    }

    private static void list(PsiBuilder builder) {
        PsiBuilder.Marker list = builder.mark();
        builder.advanceLexer();
        while (!builder.eof() && builder.getTokenType() != LispTokens.CLOSE) {
            form(builder);
        }
        if (builder.eof()) {
            builder.error("expected )");
        } else {
            builder.advanceLexer();
        }
        list.done(LispTokens.LIST);
    }

    private static void quoted(PsiBuilder builder) {
        PsiBuilder.Marker quoted = builder.mark();
        builder.advanceLexer();
        if (builder.eof() || builder.getTokenType() == LispTokens.CLOSE) {
            builder.error("expected a form after '");
        } else {
            form(builder);
        }
        quoted.done(LispTokens.QUOTED);
    }
}
