/*
 * The object model, which is that of compiled code.
 *
 * A value is a 64-bit word whose low 3 bits are its tag:
 *
 *   0  a fixnum: the word is the value times 8
 *   1  a pair: the rest of the word is the offset of its two words, `first` and `rest`
 *   2  `nil`, which is the word 2
 *   3  any other object: the rest of the word is the offset of its header
 *
 * The header is one word: the type in the low 8 bits, the length in the 56 above. A string or a
 * bytevector is its header and its bytes, padded with zeros to 8 bytes. An array is its header and
 * its elements. The length counts the bytes of the former and the elements of the latter.
 *
 * What functions, symbols and the kernel hold is the interpreter's own, which no program can
 * observe.
 *
 * Signed integers are not used: a fixnum is handled as the two's complement of its value, in a
 * `uint64_t`, so that nothing is undefined or up to the C compiler.
 *
 * None of these functions checks the type of what it is given: that is for the caller to do.
 */

#ifndef OBJECT_H
#define OBJECT_H

#include <stdint.h>

typedef uint64_t value;

#define TAG_MASK ((value)7)

enum tag { TAG_FIXNUM = 0, TAG_PAIR = 1, TAG_NIL = 2, TAG_OBJECT = 3 };

#define NIL ((value)TAG_NIL)

/* What a global variable without a definition holds. No program can get hold of it. */
#define UNBOUND ((value)4)

enum type {
    TYPE_SYMBOL = 1,
    TYPE_STRING = 2,
    TYPE_BYTES = 3,
    TYPE_ARRAY = 4,
    TYPE_FUNCTION = 5,
    TYPE_KERNEL = 6
};

/* The fixnum of a number given in two's complement. Bits beyond the 61 of a fixnum are dropped. */
value make_fixnum(uint64_t number);

int is_fixnum(value x);
int is_pair(value x);

/* Whether x is an object with a header, of this type. */
int has_type(value x, enum type type);

value make_pair(value first, value rest);
value pair_first(value pair);
value pair_rest(value pair);

/* Only for whoever is building a list, which nothing else sees yet: pairs are immutable. */
void pair_set_rest(value pair, value rest);

/* An object with a header, followed by `words` words, all zero. */
value make_object(enum type type, uint64_t length, uint64_t words);

/*
 * A string or a bytevector of `length` zero bytes. A string is immutable once whoever makes it has
 * written its bytes.
 */
value make_byte_object(enum type type, uint64_t length);

/* An array of `length` elements, each `nil`. */
value make_array(uint64_t length);

/* The length in the header. */
uint64_t object_length(value object);

/* The words after the header: the elements of an array. */
value *object_words(value object);

/* The bytes of a string or a bytevector. */
unsigned char *object_bytes(value object);

#endif
