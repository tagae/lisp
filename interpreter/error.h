/*
 * The errors that the interpreter reports. Each has one message and one exit status, the same as in
 * compiled code, so that a failing program behaves identically on both sides. An error writes the
 * line `error: <message>` to stderr and exits: there is no recovery.
 *
 * Statuses below 30 are errors in the source itself, the others happen at run time. Those that the
 * compiler checks for and the interpreter does not are missing: 11, 12, 14 and 15 (a byte, an
 * escape or an integer that Lisp-0 does not allow), 18 (a reserved name used as a variable) and 19
 * (a second definition). 10, a byte above 127, remains for the arguments of a program.
 */

#ifndef ERROR_H
#define ERROR_H

enum error {
    ERROR_NON_ASCII = 10,
    ERROR_UNTERMINATED_STRING = 13,
    ERROR_UNBALANCED_FORM = 16,
    ERROR_MALFORMED_FORM = 17,
    ERROR_UNBOUND_VARIABLE = 30,
    ERROR_NOT_A_FUNCTION = 31,
    ERROR_ARGUMENT_COUNT = 32,
    ERROR_WRONG_TYPE = 33,
    ERROR_INDEX_RANGE = 34,
    ERROR_VALUE_RANGE = 35,
    ERROR_DIVISION_BY_ZERO = 36,
    ERROR_SHIFT_RANGE = 37,
    ERROR_STACK_OVERFLOW = 38,
    ERROR_OUT_OF_MEMORY = 39,
    ERROR_CANNOT_READ = 40,
    ERROR_CANNOT_WRITE = 41,
    ERROR_WRITE_FAILED = 42
};

/* Reports the error and exits with its status. It does not return. */
void fail(enum error error);

/*
 * Reports a fixnum overflow and exits. Not an error of Lisp-0, which leaves overflow undefined: a
 * check that the interpreter can be asked to make.
 */
void fail_overflow(void);

#endif
