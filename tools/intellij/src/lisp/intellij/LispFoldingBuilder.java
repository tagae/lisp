package lisp.intellij;

import com.intellij.lang.ASTNode;
import com.intellij.lang.folding.FoldingBuilderEx;
import com.intellij.lang.folding.FoldingDescriptor;
import com.intellij.openapi.editor.Document;
import com.intellij.openapi.project.DumbAware;
import com.intellij.psi.PsiElement;
import com.intellij.psi.TokenType;
import com.intellij.psi.util.PsiTreeUtil;
import java.util.ArrayList;
import java.util.List;
import org.jetbrains.annotations.NotNull;
import org.jetbrains.annotations.Nullable;

/** A list that spans lines folds to its first two elements: {@code (def name ...)}. */
public final class LispFoldingBuilder extends FoldingBuilderEx implements DumbAware {
    @Override
    public FoldingDescriptor @NotNull [] buildFoldRegions(@NotNull PsiElement root,
                                                          @NotNull Document document,
                                                          boolean quick) {
        List<FoldingDescriptor> regions = new ArrayList<>();
        PsiTreeUtil.processElements(root, element -> {
            if (element.getNode().getElementType() == LispTokens.LIST
                    && document.getLineNumber(element.getTextRange().getStartOffset())
                        != document.getLineNumber(element.getTextRange().getEndOffset())) {
                regions.add(new FoldingDescriptor(element.getNode(), element.getTextRange()));
            }
            return true;
        });
        return regions.toArray(FoldingDescriptor.EMPTY_ARRAY);
    }

    @Override
    public @Nullable String getPlaceholderText(@NotNull ASTNode node) {
        StringBuilder text = new StringBuilder("(");
        int shown = 0;
        for (ASTNode child = node.getFirstChildNode().getTreeNext(); child != null;
                child = child.getTreeNext()) {
            if (child.getElementType() == LispTokens.CLOSE
                    || child.getElementType() == TokenType.WHITE_SPACE
                    || child.getElementType() == LispTokens.COMMENT) {
                continue;
            }
            if (shown == 2) {
                break;
            }
            text.append(shown++ == 0 ? "" : " ").append(child.getText().replaceAll("\\s+", " "));
        }
        return text.append(" ...)").toString();
    }

    @Override
    public boolean isCollapsedByDefault(@NotNull ASTNode node) {
        return false;
    }
}
