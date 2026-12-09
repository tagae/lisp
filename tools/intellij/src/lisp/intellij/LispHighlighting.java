package lisp.intellij;

import com.intellij.openapi.editor.DefaultLanguageHighlighterColors;
import com.intellij.openapi.editor.HighlighterColors;
import com.intellij.openapi.editor.colors.TextAttributesKey;

/** The colors of Lisp-0, each by default that of the language-independent color it names. */
public final class LispHighlighting {
    public static final TextAttributesKey COMMENT = TextAttributesKey.createTextAttributesKey(
            "LISP0_COMMENT", DefaultLanguageHighlighterColors.LINE_COMMENT);
    public static final TextAttributesKey STRING = TextAttributesKey.createTextAttributesKey(
            "LISP0_STRING", DefaultLanguageHighlighterColors.STRING);
    public static final TextAttributesKey INTEGER = TextAttributesKey.createTextAttributesKey(
            "LISP0_INTEGER", DefaultLanguageHighlighterColors.NUMBER);
    public static final TextAttributesKey PARENTHESES = TextAttributesKey.createTextAttributesKey(
            "LISP0_PARENTHESES", DefaultLanguageHighlighterColors.PARENTHESES);
    public static final TextAttributesKey QUOTE = TextAttributesKey.createTextAttributesKey(
            "LISP0_QUOTE", DefaultLanguageHighlighterColors.OPERATION_SIGN);
    public static final TextAttributesKey SPECIAL_FORM = TextAttributesKey.createTextAttributesKey(
            "LISP0_SPECIAL_FORM", DefaultLanguageHighlighterColors.KEYWORD);
    public static final TextAttributesKey PRIMITIVE = TextAttributesKey.createTextAttributesKey(
            "LISP0_PRIMITIVE", DefaultLanguageHighlighterColors.PREDEFINED_SYMBOL);
    public static final TextAttributesKey CONSTANT = TextAttributesKey.createTextAttributesKey(
            "LISP0_CONSTANT", DefaultLanguageHighlighterColors.CONSTANT);
    /** The name that a {@code def} defines. */
    public static final TextAttributesKey DEFINITION = TextAttributesKey.createTextAttributesKey(
            "LISP0_DEFINITION", DefaultLanguageHighlighterColors.FUNCTION_DECLARATION);
    public static final TextAttributesKey BAD_CHARACTER = TextAttributesKey.createTextAttributesKey(
            "LISP0_BAD_CHARACTER", HighlighterColors.BAD_CHARACTER);

    private LispHighlighting() {}
}
