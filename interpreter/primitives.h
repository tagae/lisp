/*
 * The primitives of Lisp-0 that work on values: all but those that deal with the system (see
 * system.h). Each takes a fixed number of operands, where `b` is a bytevector, `s` a string, `i` an
 * index, `n` a fixnum and `x` any value:
 *
 *   (pair x x) (first x) (rest x) (pair? x)
 *   (identical? x x) (symbol? x) (integer? x)
 *   (+ n n) (- n n) (* n n) (quotient n n) (< n n)
 *   (bit-and n n) (bit-or n n) (shift-left n n) (shift-right n n)
 *   (string-length s) (string-byte s i) (bytes->string b)
 *   (bytes parts) (bytes-length b) (bytes-get b i)
 *   (symbol s) (symbol-name symbol)
 *
 * A predicate gives `t` or `nil`. `first` and `rest` of `nil` are `nil`. `(bytes parts)` is a new
 * bytevector of the parts in a list, each a byte or a bytevector. `(bytes->string b)` is the string
 * of the bytes of b. No primitive changes a value.
 *
 * Arithmetic is on 61-bit signed integers and wraps. Division truncates toward zero.
 * `shift-right` keeps the sign.
 *
 * The operands are checked from left to right, the type of each before its range. An index outside
 * its object is `index out of range`. A number that a primitive cannot accept is `value out of
 * range`: a byte outside 0 to 255, or above 127 for `bytes->string`, and a shift count outside 0 to
 * 63.
 */

#ifndef PRIMITIVES_H
#define PRIMITIVES_H

#include "error.h"
#include "object.h"

/*
 * Defines the primitives. With `check_overflow`, a result of `+`, `-`, `*`, `quotient` or
 * `shift-left` that does not fit a fixnum stops the program instead of wrapping.
 */
void define_primitives(int check_overflow);

/* Fails with `wrong type` unless x is an object of this type. */
void check_type(value x, enum type type);

/*
 * The number that x is, if it is a fixnum from 0 to `limit` - 1. Fails with `wrong type` if it is
 * not a fixnum, and with `error` if it is outside that range.
 */
uint64_t check_below(value x, uint64_t limit, enum error error);

#endif
