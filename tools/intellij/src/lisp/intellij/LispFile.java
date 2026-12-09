package lisp.intellij;

import com.intellij.extapi.psi.PsiFileBase;
import com.intellij.openapi.fileTypes.FileType;
import com.intellij.psi.FileViewProvider;
import org.jetbrains.annotations.NotNull;

public final class LispFile extends PsiFileBase {
    public LispFile(@NotNull FileViewProvider provider) {
        super(provider, LispLanguage.INSTANCE);
    }

    @Override
    public @NotNull FileType getFileType() {
        return LispFileType.INSTANCE;
    }
}
