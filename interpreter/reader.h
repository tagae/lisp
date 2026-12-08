/*
 * The reader turns Lisp-0 source into the values that it denotes (see lexer.h for the syntax of the
 * tokens).
 *
 * - A list is the forms between `(` and `)`. `()` is `nil`.
 * - `'datum` is the list `(quote datum)`.
 * - The word `nil` is the value `nil`, not a symbol. Any other symbol is interned, `t` included.
 * - An integer is a fixnum.
 * - Every occurrence of a string or of a list makes an object of its own, even when two are written
 *   alike.
 *
 * An unclosed list, a stray `)` and a `'` with nothing to quote are `unbalanced form`. An error of
 * the lexer is reported as it is. Of several errors, the first one in the source is reported.
 */

#ifndef READER_H
#define READER_H

#include <stdlib.h> /* size_t */

#include "object.h"

/*
 * How deeply lists and quotes may nest: one level more is `stack overflow`. The reader recurses
 * once per level, and portable C cannot tell when its stack is about to run out, so it counts.
 */
#define READER_MAX_DEPTH 10000

/*
 * Reads the whole source and returns the list of its forms. An error in it therefore exits before
 * the caller gets any form. The source may be NULL if its length is 0.
 */
value read_source(const unsigned char *source, size_t length);

#endif
