package lisp.intellij;

import com.intellij.extapi.psi.ASTWrapperPsiElement;
import com.intellij.lang.ASTNode;
import com.intellij.lang.ParserDefinition;
import com.intellij.lang.PsiParser;
import com.intellij.lexer.Lexer;
import com.intellij.openapi.project.Project;
import com.intellij.psi.FileViewProvider;
import com.intellij.psi.PsiElement;
import com.intellij.psi.PsiFile;
import com.intellij.psi.tree.IFileElementType;
import com.intellij.psi.tree.TokenSet;
import org.jetbrains.annotations.NotNull;

public final class LispParserDefinition implements ParserDefinition {
    @Override
    public @NotNull Lexer createLexer(Project project) {
        return new LispLexer();
    }

    @Override
    public @NotNull PsiParser createParser(Project project) {
        return new LispParser();
    }

    @Override
    public @NotNull IFileElementType getFileNodeType() {
        return LispTokens.FILE;
    }

    @Override
    public @NotNull TokenSet getCommentTokens() {
        return LispTokens.COMMENTS;
    }

    @Override
    public @NotNull TokenSet getStringLiteralElements() {
        return LispTokens.STRINGS;
    }

    @Override
    public @NotNull PsiElement createElement(ASTNode node) {
        return new ASTWrapperPsiElement(node);
    }

    @Override
    public @NotNull PsiFile createFile(@NotNull FileViewProvider viewProvider) {
        return new LispFile(viewProvider);
    }
}
