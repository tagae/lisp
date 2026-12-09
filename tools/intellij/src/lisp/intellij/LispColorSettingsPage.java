package lisp.intellij;

import com.intellij.openapi.editor.colors.TextAttributesKey;
import com.intellij.openapi.fileTypes.SyntaxHighlighter;
import com.intellij.openapi.options.colors.AttributesDescriptor;
import com.intellij.openapi.options.colors.ColorDescriptor;
import com.intellij.openapi.options.colors.ColorSettingsPage;
import java.util.Map;
import javax.swing.Icon;
import org.jetbrains.annotations.NotNull;
import org.jetbrains.annotations.Nullable;

/** Settings | Editor | Color Scheme | Lisp-0. */
public final class LispColorSettingsPage implements ColorSettingsPage {
    private static final AttributesDescriptor[] ATTRIBUTES = {
        new AttributesDescriptor("Comment", LispHighlighting.COMMENT),
        new AttributesDescriptor("String", LispHighlighting.STRING),
        new AttributesDescriptor("Integer", LispHighlighting.INTEGER),
        new AttributesDescriptor("Parentheses", LispHighlighting.PARENTHESES),
        new AttributesDescriptor("Quote", LispHighlighting.QUOTE),
        new AttributesDescriptor("Special form", LispHighlighting.SPECIAL_FORM),
        new AttributesDescriptor("Primitive", LispHighlighting.PRIMITIVE),
        new AttributesDescriptor("t and nil", LispHighlighting.CONSTANT),
        new AttributesDescriptor("Defined name", LispHighlighting.DEFINITION),
        new AttributesDescriptor("Bad character", LispHighlighting.BAD_CHARACTER),
    };

    private static final String DEMO = """
            ; A function that sums 1 to n, in tail position.
            (def sum-to
              (fn (n total)
                (if (< 0 n)
                    (sum-to (- n 1) (+ total n))
                    total)))

            (def names '(first "second\\n" 0x2A -7 t nil))
            (print "done\\n")
            """;

    @Override
    public @Nullable Icon getIcon() {
        return LispIcons.FILE;
    }

    @Override
    public @NotNull SyntaxHighlighter getHighlighter() {
        return new LispSyntaxHighlighter();
    }

    @Override
    public @NotNull String getDemoText() {
        return DEMO;
    }

    @Override
    public @Nullable Map<String, TextAttributesKey> getAdditionalHighlightingTagToDescriptorMap() {
        return null;
    }

    @Override
    public AttributesDescriptor @NotNull [] getAttributeDescriptors() {
        return ATTRIBUTES;
    }

    @Override
    public ColorDescriptor @NotNull [] getColorDescriptors() {
        return ColorDescriptor.EMPTY_ARRAY;
    }

    @Override
    public @NotNull String getDisplayName() {
        return "Lisp-0";
    }
}
