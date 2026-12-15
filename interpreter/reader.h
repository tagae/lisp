/*
 * The reader turns Lisp-0 source into the values that it denotes.
 *
 * - The blanks are space, tab, line feed and carriage return. A comment runs from `;` to the next
 *   line feed.
 * - A list is the forms between `(` and `)`, and so is what is between `[` and `]`, which takes
 *   care of the parameters of a `fn` and of the bindings of a `let`. `()` is `nil`.
 * - `'datum` is the list `(quote datum)`.
 * - A string is between double quotes, with the escapes `\n`, `\\` and `\"`.
 * - A word is a run of bytes up to a blank, a parenthesis, a bracket, `'`, `"` or `;`. One that
 *   starts with a digit, or with a sign and a digit, is an integer: decimal, or hexadecimal after
 *   `0x`. The word `nil` is the value `nil`, not a symbol. Any other word is an interned symbol,
 *   `t` included.
 * - Every occurrence of a string or of a list makes an object of its own, even when two are written
 *   alike.
 *
 * It reports only what keeps it from reading on: an unclosed list, a stray `)` or `]` and a `'`
 * with nothing to quote are `unbalanced form`, and a string that the source ends in is
 * `unterminated string`. Of several, the first one in the source is reported. The rest of what is
 * wrong in a source (a byte that Lisp-0 does not allow, an escape, an integer that is malformed or
 * does not fit a fixnum, brackets in place of parentheses or the reverse) is the compiler's to
 * find: what this reader makes of it is undefined.
 *
 * It assumes an ASCII execution character set.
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
