package lisp.intellij;

import com.intellij.lexer.Lexer;
import com.intellij.openapi.editor.colors.TextAttributesKey;
import com.intellij.openapi.fileTypes.SyntaxHighlighterBase;
import com.intellij.psi.TokenType;
import com.intellij.psi.tree.IElementType;
import org.jetbrains.annotations.NotNull;

public final class LispSyntaxHighlighter extends SyntaxHighlighterBase {
    @Override
    public @NotNull Lexer getHighlightingLexer() {
        return new LispLexer();
    }

    @Override
    public TextAttributesKey @NotNull [] getTokenHighlights(IElementType type) {
        TextAttributesKey key = keyOf(type);
        return key == null ? TextAttributesKey.EMPTY_ARRAY : new TextAttributesKey[] {key};
    }

    private static TextAttributesKey keyOf(IElementType type) {
        if (type == LispTokens.COMMENT) {
            return LispHighlighting.COMMENT;
        } else if (type == LispTokens.STRING) {
            return LispHighlighting.STRING;
        } else if (type == LispTokens.INTEGER) {
            return LispHighlighting.INTEGER;
        } else if (type == LispTokens.OPEN || type == LispTokens.CLOSE) {
            return LispHighlighting.PARENTHESES;
        } else if (type == LispTokens.QUOTE) {
            return LispHighlighting.QUOTE;
        } else if (type == LispTokens.SPECIAL_FORM) {
            return LispHighlighting.SPECIAL_FORM;
        } else if (type == LispTokens.PRIMITIVE) {
            return LispHighlighting.PRIMITIVE;
        } else if (type == LispTokens.CONSTANT) {
            return LispHighlighting.CONSTANT;
        } else if (type == TokenType.BAD_CHARACTER) {
            return LispHighlighting.BAD_CHARACTER;
        }
        return null;
    }
}
