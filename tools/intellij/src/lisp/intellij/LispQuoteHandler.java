package lisp.intellij;

import com.intellij.codeInsight.editorActions.SimpleTokenSetQuoteHandler;

/** Typing a double quote writes the pair, and typing the closing one steps over it. */
public final class LispQuoteHandler extends SimpleTokenSetQuoteHandler {
    public LispQuoteHandler() {
        super(LispTokens.STRING);
    }
}
