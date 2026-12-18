/*
 * Checks what only the interpreter's reader (interpreter/reader.c) does: it reads brackets as it
 * does parentheses, takes a source of no bytes, and stops at a depth of nesting. Each case of
 * reading writes the forms of a source back as text (see print.h), which it compares with the
 * expected text.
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

static void check_forms(void) {
    CHECK_READ("", "()");
    CHECK_READ("  ; nothing\n", "()");
    CHECK_READ("[]", "(())");
    CHECK_READ("[a (b [c]) d]", "((a (b (c)) d))");
    CHECK_READ("a[b]c", "(a (b) c)");
    /* A carriage return alone is a blank, which does not end a comment. */
    CHECK_READ("a\rb\tc ;d\re\nf", "(a b c f)");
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
    check_limits();
    if (failures > 0) {
        fprintf(stderr, "check-reader: %d failed\n", failures);
        return 1;
    }
    return 0;
}
