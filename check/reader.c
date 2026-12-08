/*
 * Checks the reader (interpreter/reader.c). Each case reads a source and writes its forms back as
 * text, which it compares with the expected text. In that text, a list is written in parentheses,
 * `nil` as `()`, a quoted datum as the list that it is, and a string between double quotes with the
 * escapes `\"`, `\\` and `\n`.
 *
 * Usage: check-reader, built and run by `make test` with every C compiler in COMPILERS.
 *
 * An error ends the process, so check/errors runs this program once for each source that fails:
 * `check-reader read SOURCE` reads it, `check-reader nest-lists DEPTH` and
 * `check-reader nest-quotes DEPTH` read a source nested that deep.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "../interpreter/object.h"
#include "../interpreter/reader.h"
#include "../interpreter/symbol.h"

static int failures;

#define CHECK(condition) check(__LINE__, #condition, (condition))
#define CHECK_READ(source, expected) check_read(__LINE__, source, expected)

static void check(int line, const char *condition, int holds)
{
    if (!holds) {
        fprintf(stderr, "check/reader.c:%d: %s\n", line, condition);
        failures++;
    }
}

struct text {
    char data[1024];
    size_t length;
};

static void put(struct text *text, char c)
{
    if (text->length + 1 >= sizeof text->data) {
        fprintf(stderr, "check-reader: the text of a case is too long\n");
        exit(2);
    }
    text->data[text->length++] = c;
    text->data[text->length] = '\0';
}

static void put_bytes(struct text *text, value string, int escape)
{
    uint64_t i;

    for (i = 0; i < object_length(string); i++) {
        char c = (char)object_bytes(string)[i];

        if (escape && (c == '"' || c == '\\' || c == '\n')) {
            put(text, '\\');
            c = c == '\n' ? 'n' : c;
        }
        put(text, c);
    }
}

static void put_fixnum(struct text *text, value x)
{
    int negative = (x >> 63) != 0;
    uint64_t magnitude = (negative ? 0 - x : x) / 8;
    char digits[32];
    char *digit;

    snprintf(digits, sizeof digits, "%s%lu", negative ? "-" : "", (unsigned long)magnitude);
    for (digit = digits; *digit != '\0'; digit++) {
        put(text, *digit);
    }
}

static void put_value(struct text *text, value x)
{
    if (x == NIL) {
        put(text, '(');
        put(text, ')');
    } else if (is_fixnum(x)) {
        put_fixnum(text, x);
    } else if (is_pair(x)) {
        put(text, '(');
        for (; is_pair(x); x = pair_rest(x)) {
            put_value(text, pair_first(x));
            if (pair_rest(x) != NIL) {
                put(text, ' ');
            }
        }
        if (x != NIL) {
            put(text, '?'); /* The reader makes no list that ends otherwise. */
        }
        put(text, ')');
    } else if (has_type(x, TYPE_SYMBOL)) {
        put_bytes(text, symbol_name(x), 0);
    } else if (has_type(x, TYPE_STRING)) {
        put(text, '"');
        put_bytes(text, x, 1);
        put(text, '"');
    } else {
        put(text, '?');
    }
}

static value read_text(const char *source)
{
    return read_source((const unsigned char *)source, strlen(source));
}

/* The expected text is that of the list of the forms of the source. */
static void check_read(int line, const char *source, const char *expected)
{
    struct text text;

    text.length = 0;
    text.data[0] = '\0';
    put_value(&text, read_text(source));
    if (strcmp(text.data, expected) != 0) {
        fprintf(stderr, "check/reader.c:%d: read %s, expected %s\n", line, text.data, expected);
        failures++;
    }
}

static value first_form(const char *source)
{
    return pair_first(read_text(source));
}

static void check_forms(void)
{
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
    CHECK_READ("'a", "((quote a))");
    CHECK_READ("''a", "((quote (quote a)))");
    CHECK_READ("'(a 'b) c", "((quote (a (quote b))) c)");
    CHECK_READ("' ; why\n a", "((quote a))");
    CHECK_READ("nil (nil) 'nil", "(() (()) (quote ()))");
    CHECK_READ("nils ni NIL t", "(nils ni NIL t)");
}

static void check_identity(void)
{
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
static value read_nested(char opening, const char *closing, size_t depth)
{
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

static void check_limits(void)
{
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

int main(int argc, char **argv)
{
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
