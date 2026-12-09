package lisp.intellij;

import com.intellij.openapi.fileTypes.LanguageFileType;
import javax.swing.Icon;
import org.jetbrains.annotations.NotNull;

public final class LispFileType extends LanguageFileType {
    public static final LispFileType INSTANCE = new LispFileType();

    private LispFileType() {
        super(LispLanguage.INSTANCE);
    }

    @Override
    public @NotNull String getName() {
        return "Lisp-0";
    }

    @Override
    public @NotNull String getDescription() {
        return "Lisp-0 source";
    }

    @Override
    public @NotNull String getDefaultExtension() {
        return "lisp";
    }

    @Override
    public Icon getIcon() {
        return LispIcons.FILE;
    }
}
