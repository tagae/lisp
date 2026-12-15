/*
 * Checks the reader (interpreter/reader.c). Each case reads a source and writes its forms back as
 * text (see print.h), which it compares with the expected text.
 *
 * Usage: check-reader, built and run by `make test` with every C compiler in COMPILERS.
 *
 * An error ends the process, so check/errors runs this program once for each source that fails:
 * `check-reader read SOURCE` reads it, `check-reader nest-lists DEPTH` and
 * `check-reader nest-quotes DEPTH` read a source nested that deep.
 */

#include "../interpreter/reader.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "../interpreter/object.h"
#include "../interpreter/symbol.h"
#include "print.h"

static int failures;

#define CHECK(condition) check(__LINE__, #condition, (condition))
#define CHECK_READ(source, expected) check_read(__LINE__, source, expected)

static void check(int line, const char *condition, int holds) {
    if (!holds) {
        fprintf(stderr, "check/reader.c:%d: %s\n", line, condition);
        failures++;
    }
}

static value read_text(const char *source) {
    return read_source((const unsigned char *)source, strlen(source));
}

/* The expected text is that of the list of the forms of the source. */
static void check_read(int line, const char *source, const char *expected) {
    struct text text;

    print_value(&text, read_text(source));
    if (strcmp(text.data, expected) != 0) {
        fprintf(stderr, "check/reader.c:%d: read %s, expected %s\n", line, text.data, expected);
        failures++;
    }
}

static value first_form(const char *source) { return pair_first(read_text(source)); }

static void check_forms(void) {
    CHECK_READ("", "()");
    CHECK_READ("  ; nothing\n", "()");
    CHECK_READ("a", "(a)");
    CHECK_READ("a b c", "(a b c)");
    CHECK_READ("()", "(())");
    CHECK_READ("(a)", "((a))");
    CHECK_READ("(a (b c) () d)", "((a (b c) () d))");
    CHECK_READ("(a;)\n)", "((a))");
    CHECK_READ("0 7 -7 +7 0x1f", "(0 7 -7 7 31)");
    CHECK_READ("1152921504606846975 -1152921504606846976",
               "(1152921504606846975 -1152921504606846976)");
    CHECK_READ("\"\" \"a b\" \"\\\"\\\\\\n\"", "(\"\" \"a b\" \"\\\"\\\\\\n\")");
    CHECK_READ("[]", "(())");
    CHECK_READ("[a (b [c]) d]", "((a (b (c)) d))");
    CHECK_READ("'a", "((quote a))");
    CHECK_READ("''a", "((quote (quote a)))");
    CHECK_READ("'(a 'b) c", "((quote (a (quote b))) c)");
    CHECK_READ("' ; why\n a", "((quote a))");
    CHECK_READ("nil (nil) 'nil", "(() (()) (quote ()))");
    CHECK_READ("nils ni NIL t", "(nils ni NIL t)");

    /* What ends a word: blanks, parentheses, brackets, quotes and comments. */
    CHECK_READ("a'b a(b)c a\"b\" a[b]c", "(a (quote b) a (b) c a \"b\" a (b) c)");
    CHECK_READ("a\rb\tc ;d\re\nf", "(a b c f)");
    CHECK_READ("foo-bar? *x* a/b <= x.y A1 + - -x +x +-1 ...",
               "(foo-bar? *x* a/b <= x.y A1 + - -x +x +-1 ...)");
    CHECK_READ("12'a 12(b)", "(12 (quote a) 12 (b))");

    /* Integers, at the limits of a fixnum too. */
    CHECK_READ("007 -0 0x1F 0xaB -0x10 +0x10", "(7 0 31 171 -16 16)");
    CHECK_READ("0xFFFFFFFFFFFFFFF -0x1000000000000000 000000000000000000000000000000001",
               "(1152921504606846975 -1152921504606846976 1)");

    /* Strings hold any byte but `"` and `\\`, which are escaped. */
    CHECK_READ("\"a ( ) ' ; c\" \"a\"\"b\"", "(\"a ( ) ' ; c\" \"a\" \"b\")");
    CHECK_READ("\"\\\\n\"", "(\"\\\\n\")");
}

static void check_identity(void) {
    value forms = read_text("a a \"s\" \"s\" (b) (b) \"\" \"\"");
    value x[8];
    int i;

    for (i = 0; i < 8; i++, forms = pair_rest(forms)) {
        x[i] = pair_first(forms);
    }
    CHECK(x[0] == x[1]);
    CHECK(x[0] == intern((const unsigned char *)"a", 1));
    CHECK(x[2] != x[3]);
    CHECK(x[4] != x[5]);
    CHECK(x[6] != x[7]);
    CHECK(first_form("nil") == NIL);
    CHECK(first_form("t") == intern((const unsigned char *)"t", 1));
    CHECK(read_source(NULL, 0) == NIL);
}

/* A source of `opening` repeated `depth` times, then `a`, then `closing` as many times. */
static value read_nested(char opening, const char *closing, size_t depth) {
    size_t closing_length = strlen(closing);
    size_t length = depth + 1 + depth * closing_length;
    char *source = malloc(length);
    value forms;
    size_t i;

    if (source == NULL) {
        exit(2);
    }
    memset(source, opening, depth);
    source[depth] = 'a';
    for (i = 0; i < depth * closing_length; i++) {
        source[depth + 1 + i] = closing[i % closing_length];
    }
    forms = read_source((const unsigned char *)source, length);
    free(source);
    return forms;
}

static void check_limits(void) {
    static char source[3 * 100000];
    value forms;
    size_t count = 0;
    size_t i;

    CHECK(is_pair(read_nested('(', ")", READER_MAX_DEPTH)));
    CHECK(is_pair(read_nested('\'', "", READER_MAX_DEPTH)));

    /* Depth is not length: neither many elements nor many lists side by side add up. */
    for (i = 0; i < sizeof source; i++) {
        source[i] = "()'"[i % 3];
    }
    source[sizeof source - 1] = 'a';
    for (forms = read_source((const unsigned char *)source, sizeof source); is_pair(forms);
         forms = pair_rest(forms)) {
        count++;
    }
    /* `()`, then `'()` 99999 times, then `a`. */
    CHECK(count == 100001);
}

int main(int argc, char **argv) {
    if (argc == 3 && strcmp(argv[1], "read") == 0) {
        read_text(argv[2]);
        return 0;
    }
    if (argc == 3 && strcmp(argv[1], "nest-lists") == 0) {
        read_nested('(', ")", (size_t)atoi(argv[2]));
        return 0;
    }
    if (argc == 3 && strcmp(argv[1], "nest-quotes") == 0) {
        read_nested('\'', "", (size_t)atoi(argv[2]));
        return 0;
    }
    if (argc > 1) {
        return 2;
    }
    check_forms();
    check_identity();
    check_limits();
    if (failures > 0) {
        fprintf(stderr, "check-reader: %d failed\n", failures);
        return 1;
    }
    return 0;
}
