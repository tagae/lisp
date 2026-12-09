package lisp.intellij;

import com.intellij.psi.tree.IElementType;
import com.intellij.psi.tree.IFileElementType;
import com.intellij.psi.tree.TokenSet;

/** The kinds of token and of composite element. */
public final class LispTokens {
    public static final IElementType COMMENT = new IElementType("COMMENT", LispLanguage.INSTANCE);
    public static final IElementType OPEN = new IElementType("OPEN", LispLanguage.INSTANCE);
    public static final IElementType CLOSE = new IElementType("CLOSE", LispLanguage.INSTANCE);
    public static final IElementType QUOTE = new IElementType("QUOTE", LispLanguage.INSTANCE);
    public static final IElementType INTEGER = new IElementType("INTEGER", LispLanguage.INSTANCE);
    public static final IElementType STRING = new IElementType("STRING", LispLanguage.INSTANCE);
    public static final IElementType SYMBOL = new IElementType("SYMBOL", LispLanguage.INSTANCE);
    /** The names that are reserved: the special forms. */
    public static final IElementType SPECIAL_FORM =
            new IElementType("SPECIAL_FORM", LispLanguage.INSTANCE);
    public static final IElementType PRIMITIVE =
            new IElementType("PRIMITIVE", LispLanguage.INSTANCE);
    /** {@code t} and {@code nil}, which are reserved too. */
    public static final IElementType CONSTANT = new IElementType("CONSTANT", LispLanguage.INSTANCE);

    public static final IElementType LIST = new IElementType("LIST", LispLanguage.INSTANCE);
    /** A quote and the form that it quotes. */
    public static final IElementType QUOTED = new IElementType("QUOTED", LispLanguage.INSTANCE);

    public static final IFileElementType FILE = new IFileElementType(LispLanguage.INSTANCE);

    public static final TokenSet COMMENTS = TokenSet.create(COMMENT);
    public static final TokenSet STRINGS = TokenSet.create(STRING);

    private LispTokens() {}
}
