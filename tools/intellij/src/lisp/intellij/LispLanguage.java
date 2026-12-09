package lisp.intellij;

import com.intellij.lang.Language;

public final class LispLanguage extends Language {
    public static final LispLanguage INSTANCE = new LispLanguage();

    private LispLanguage() {
        super("Lisp0");
    }
}
