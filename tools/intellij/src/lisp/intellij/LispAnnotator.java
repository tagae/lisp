package lisp.intellij;

import com.intellij.lang.annotation.AnnotationHolder;
import com.intellij.lang.annotation.Annotator;
import com.intellij.lang.annotation.HighlightSeverity;
import com.intellij.openapi.util.TextRange;
import com.intellij.psi.PsiElement;
import com.intellij.psi.PsiWhiteSpace;
import com.intellij.psi.tree.IElementType;
import org.jetbrains.annotations.NotNull;

/**
 * Reports what the interpreter's lexer rejects within a token (see LispSyntax): an integer that is
 * malformed or out of range, a bad escape or an unterminated string, and a character that is not
 * allowed in a comment or a string. It also marks the name that a {@code def} defines.
 */
public final class LispAnnotator implements Annotator {
    @Override
    public void annotate(@NotNull PsiElement element, @NotNull AnnotationHolder holder) {
        IElementType type = element.getNode().getElementType();
        CharSequence text = element.getNode().getChars();
        LispSyntax.Problem problem = LispSyntax.problem(type, text);
        if (type == LispTokens.SYMBOL && isDefinedName(element)) {
            holder.newSilentAnnotation(HighlightSeverity.INFORMATION)
                    .textAttributes(LispHighlighting.DEFINITION).create();
        }
        if (problem != null) {
            int start = element.getTextRange().getStartOffset() + problem.offset();
            holder.newAnnotation(HighlightSeverity.ERROR, problem.message())
                    .range(TextRange.from(start, problem.length())).create();
        }
    }

    /** Is the symbol the second element of a list that starts with {@code def}? */
    private static boolean isDefinedName(PsiElement symbol) {
        PsiElement def = previous(symbol);
        if (def == null || def.getNode().getElementType() != LispTokens.SPECIAL_FORM
                || !def.getText().equals("def")) {
            return false;
        }
        PsiElement open = previous(def);
        return open != null && open.getNode().getElementType() == LispTokens.OPEN;
    }

    /** The previous sibling that is not a blank or a comment. */
    private static PsiElement previous(PsiElement element) {
        PsiElement sibling = element.getPrevSibling();
        while (sibling instanceof PsiWhiteSpace
                || (sibling != null && sibling.getNode().getElementType() == LispTokens.COMMENT)) {
            sibling = sibling.getPrevSibling();
        }
        return sibling;
    }
}
