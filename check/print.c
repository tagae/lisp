/*
 * Writes values as text (see print.h).
 */

#include "print.h"

#include <stdio.h>
#include <stdlib.h>

#include "../interpreter/symbol.h"

static void put(struct text *text, char c) {
    if (text->length + 1 >= sizeof text->data) {
        fprintf(stderr, "check: the text of a value is too long\n");
        exit(2);
    }
    text->data[text->length++] = c;
    text->data[text->length] = '\0';
}

static void put_string(struct text *text, const char *string) {
    for (; *string != '\0'; string++) {
        put(text, *string);
    }
}

static void put_bytes(struct text *text, value string, int escape) {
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

static void put_fixnum(struct text *text, value x) {
    int negative = (x >> 63) != 0;
    uint64_t magnitude = (negative ? 0 - x : x) / 8;
    char digits[32];

    snprintf(digits, sizeof digits, "%s%lu", negative ? "-" : "", (unsigned long)magnitude);
    put_string(text, digits);
}

static void put_value(struct text *text, value x) {
    if (x == NIL) {
        put_string(text, "()");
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
            put_string(text, ". ");
            put_value(text, x);
        }
        put(text, ')');
    } else if (has_type(x, TYPE_SYMBOL)) {
        put_bytes(text, symbol_name(x), 0);
    } else if (has_type(x, TYPE_STRING)) {
        put(text, '"');
        put_bytes(text, x, 1);
        put(text, '"');
    } else if (has_type(x, TYPE_FUNCTION)) {
        put_string(text, "fn");
    } else {
        put(text, '?');
    }
}

void print_value(struct text *text, value x) {
    text->length = 0;
    text->data[0] = '\0';
    put_value(text, x);
}
