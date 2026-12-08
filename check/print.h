/*
 * Writes values as text, for the checks to compare: a list in parentheses, `nil` as `()`, a symbol
 * as its name, a fixnum in decimal, a string between double quotes with the escapes `\"`, `\\` and
 * `\n`, a function as `fn`, and anything else as `?`.
 */

#ifndef PRINT_H
#define PRINT_H

#include <stdlib.h> /* size_t */

#include "../interpreter/object.h"

struct text {
    char data[1024];
    size_t length;
};

/* Sets the text to that of the value. Exits if it does not fit. */
void print_value(struct text *text, value x);

#endif
