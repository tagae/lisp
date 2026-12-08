/*
 * The error exit (see error.h).
 *
 * Strict C99, standard library only, no compiler extensions.
 */

#include <stdio.h>
#include <stdlib.h>

#include "error.h"

static const char *message(enum error error)
{
    switch (error) {
    case ERROR_NON_ASCII:
        return "non-ASCII byte";
    case ERROR_BAD_CHARACTER:
        return "bad character";
    case ERROR_BAD_ESCAPE:
        return "bad escape";
    case ERROR_UNTERMINATED_STRING:
        return "unterminated string";
    case ERROR_BAD_INTEGER:
        return "bad integer";
    case ERROR_INTEGER_RANGE:
        return "integer out of range";
    case ERROR_UNBALANCED_FORM:
        return "unbalanced form";
    case ERROR_MALFORMED_FORM:
        return "malformed special form";
    case ERROR_UNBOUND_VARIABLE:
        return "unbound variable";
    case ERROR_NOT_A_FUNCTION:
        return "not a function";
    case ERROR_ARGUMENT_COUNT:
        return "wrong number of arguments";
    case ERROR_WRONG_TYPE:
        return "wrong type";
    case ERROR_INDEX_RANGE:
        return "index out of range";
    case ERROR_VALUE_RANGE:
        return "value out of range";
    case ERROR_DIVISION_BY_ZERO:
        return "division by zero";
    case ERROR_SHIFT_RANGE:
        return "shift count out of range";
    case ERROR_STACK_OVERFLOW:
        return "stack overflow";
    case ERROR_OUT_OF_MEMORY:
        return "out of memory";
    case ERROR_CANNOT_READ:
        return "cannot read file";
    case ERROR_CANNOT_WRITE:
        return "cannot write file";
    case ERROR_WRITE_FAILED:
        return "write failed";
    }
    return "unknown error";
}

void fail(enum error error)
{
    fprintf(stderr, "error: %s\n", message(error));
    exit(error);
}

void fail_overflow(void)
{
    fprintf(stderr, "check: fixnum overflow\n");
    exit(50);
}
