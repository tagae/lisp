/*
 * The reader (see reader.h).
 *
 * Strict C99, standard library only, no compiler extensions.
 */

#include "reader.h"

#include <string.h>

#include "error.h"
#include "symbol.h"

struct reader {
    const unsigned char *cursor;
    const unsigned char *end;
};

static int is_blank(unsigned char c) { return c == ' ' || c == '\t' || c == '\n' || c == '\r'; }

/* What ends a word, besides the end of the source. */
static int ends_word(unsigned char c) {
    return is_blank(c) || c == '(' || c == ')' || c == '[' || c == ']' || c == '\'' || c == '"' ||
           c == ';';
}

static int is_digit(unsigned char c) { return c >= '0' && c <= '9'; }

/* The value of a hexadecimal digit. What is not a digit counts as 0. */
static uint64_t digit_value(unsigned char c) {
    if (is_digit(c)) {
        return (uint64_t)(c - '0');
    }
    if (c >= 'a' && c <= 'f') {
        return (uint64_t)(c - 'a' + 10);
    }
    if (c >= 'A' && c <= 'F') {
        return (uint64_t)(c - 'A' + 10);
    }
    return 0;
}

/* Moves past blanks and comments, and gives whether anything is left. */
static int skip_blanks(struct reader *reader) {
    while (reader->cursor != reader->end) {
        if (*reader->cursor == ';') {
            while (reader->cursor != reader->end && *reader->cursor != '\n') {
                reader->cursor++;
            }
        } else if (is_blank(*reader->cursor)) {
            reader->cursor++;
        } else {
            return 1;
        }
    }
    return 0;
}

/* Adds x at the end of the list from `head` to `tail`, which nothing else sees yet. */
static void append(value *head, value *tail, value x) {
    value pair = make_pair(x, NIL);

    if (*head == NIL) {
        *head = pair;
    } else {
        pair_set_rest(*tail, pair);
    }
    *tail = pair;
}

/* The depth one level further down. */
static int deeper(int depth) {
    if (depth == READER_MAX_DEPTH) {
        fail(ERROR_STACK_OVERFLOW);
    }
    return depth + 1;
}

/* A string, from just after its opening quote. */
static value read_string(struct reader *reader) {
    const unsigned char *start = reader->cursor;
    const unsigned char *p;
    size_t length = 0;
    unsigned char *out;
    value string;

    for (p = start; p != reader->end && *p != '"'; p++, length++) {
        if (*p == '\\' && ++p == reader->end) {
            break;
        }
    }
    if (p == reader->end) {
        fail(ERROR_UNTERMINATED_STRING);
    }
    reader->cursor = p + 1;
    string = make_byte_object(TYPE_STRING, length);
    out = object_bytes(string);
    for (p = start; *p != '"'; p++) {
        if (*p == '\\') {
            p++;
            *out++ = *p == 'n' ? '\n' : *p;
        } else {
            *out++ = *p;
        }
    }
    return string;
}

/* Does the word start like an integer: an optional sign, then a digit? */
static int looks_like_integer(const unsigned char *p, const unsigned char *end) {
    if (p != end && (*p == '+' || *p == '-')) {
        p++;
    }
    return p != end && is_digit(*p);
}

/* The integer that the word is. Its digits wrap, which only an integer out of range shows. */
static value parse_integer(const unsigned char *p, const unsigned char *end) {
    int negative = *p == '-';
    uint64_t base = 10;
    uint64_t magnitude = 0;

    if (*p == '+' || *p == '-') {
        p++;
    }
    if (end - p > 1 && p[0] == '0' && p[1] == 'x') {
        base = 16;
        p += 2;
    }
    for (; p != end; p++) {
        magnitude = magnitude * base + digit_value(*p);
    }
    return make_fixnum(negative ? 0 - magnitude : magnitude);
}

/* A symbol, an integer or `nil`: the longest run of bytes that end no word. */
static value read_word(struct reader *reader) {
    const unsigned char *start = reader->cursor;
    size_t length;

    while (reader->cursor != reader->end && !ends_word(*reader->cursor)) {
        reader->cursor++;
    }
    length = (size_t)(reader->cursor - start);
    if (looks_like_integer(start, reader->cursor)) {
        return parse_integer(start, reader->cursor);
    }
    if (length == 3 && memcmp(start, "nil", 3) == 0) {
        return NIL;
    }
    return intern(start, length);
}

static value read_form(struct reader *reader, int depth);

/* The forms up to `end`, from just after `(` or `[`. A loop: a long list is not a deep one. */
static value read_list(struct reader *reader, unsigned char end, int depth) {
    value head = NIL;
    value tail = NIL;

    for (;;) {
        if (!skip_blanks(reader)) {
            fail(ERROR_UNBALANCED_FORM);
        }
        if (*reader->cursor == end) {
            reader->cursor++;
            return head;
        }
        append(&head, &tail, read_form(reader, depth));
    }
}

/* The form at the cursor, which is past blanks and comments and not at the end. */
static value read_form(struct reader *reader, int depth) {
    value datum;

    switch (*reader->cursor) {
    case '(':
        reader->cursor++;
        return read_list(reader, ')', deeper(depth));
    case '[':
        reader->cursor++;
        return read_list(reader, ']', deeper(depth));
    case ')':
    case ']':
        break;
    case '\'':
        reader->cursor++;
        depth = deeper(depth);
        if (!skip_blanks(reader)) {
            break;
        }
        datum = read_form(reader, depth);
        return make_pair(intern((const unsigned char *)"quote", 5), make_pair(datum, NIL));
    case '"':
        reader->cursor++;
        return read_string(reader);
    default:
        return read_word(reader);
    }
    fail(ERROR_UNBALANCED_FORM);
    return NIL;
}

value read_source(const unsigned char *source, size_t length) {
    struct reader reader;
    value head = NIL;
    value tail = NIL;

    reader.cursor = source;
    /* Adding to a null pointer is undefined, even when adding nothing. */
    reader.end = length > 0 ? source + length : source;
    while (skip_blanks(&reader)) {
        append(&head, &tail, read_form(&reader, 0));
    }
    return head;
}
