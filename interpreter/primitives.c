/*
 * The primitives on values (see primitives.h). All arithmetic is on the tagged words, as
 * `uint64_t`: no signed type is used, so nothing is undefined or up to the C compiler.
 *
 * Strict C99, standard library only, no compiler extensions.
 */

#include <string.h>

#include "eval.h"
#include "primitives.h"
#include "symbol.h"

#define SIGN (((value)1) << 63)

static value truth; /* The symbol `t`. */
static int checking_overflow;

void check_type(value x, enum type type)
{
    if (!has_type(x, type)) {
        fail(ERROR_WRONG_TYPE);
    }
}

static void check_fixnum(value x)
{
    if (!is_fixnum(x)) {
        fail(ERROR_WRONG_TYPE);
    }
}

static void check_fixnums(const value *x)
{
    check_fixnum(x[0]);
    check_fixnum(x[1]);
}

uint64_t check_below(value x, uint64_t limit, enum error error)
{
    check_fixnum(x);
    if ((x & SIGN) != 0 || (x >> 3) >= limit) {
        fail(error);
    }
    return x >> 3;
}

static value truth_of(int holds)
{
    return holds ? truth : NIL;
}

static void check_overflow(int overflowed)
{
    if (checking_overflow && overflowed) {
        fail_overflow();
    }
}

/* Pairs. */

static value primitive_pair(const value *x)
{
    return make_pair(x[0], x[1]);
}

static void check_list_operand(value x)
{
    if (x != NIL && !is_pair(x)) {
        fail(ERROR_WRONG_TYPE);
    }
}

static value primitive_first(const value *x)
{
    check_list_operand(x[0]);
    return x[0] == NIL ? NIL : pair_first(x[0]);
}

static value primitive_rest(const value *x)
{
    check_list_operand(x[0]);
    return x[0] == NIL ? NIL : pair_rest(x[0]);
}

static value primitive_is_pair(const value *x)
{
    return truth_of(is_pair(x[0]));
}

/* Types and identity. */

static value primitive_is_identical(const value *x)
{
    return truth_of(x[0] == x[1]);
}

static value primitive_is_symbol(const value *x)
{
    return truth_of(has_type(x[0], TYPE_SYMBOL));
}

static value primitive_is_string(const value *x)
{
    return truth_of(has_type(x[0], TYPE_STRING));
}

static value primitive_is_bytes(const value *x)
{
    return truth_of(has_type(x[0], TYPE_BYTES));
}

static value primitive_is_vector(const value *x)
{
    return truth_of(has_type(x[0], TYPE_VECTOR));
}

static value primitive_is_integer(const value *x)
{
    return truth_of(is_fixnum(x[0]));
}

/* Arithmetic. */

/* The absolute value of the number that a fixnum word stands for, at most 2^60. */
static uint64_t magnitude(value x)
{
    return ((x & SIGN) != 0 ? 0 - x : x) >> 3;
}

/* The largest magnitude that a fixnum of this sign has. */
static uint64_t largest_magnitude(int negative)
{
    return (((uint64_t)1) << 60) - (negative ? 0 : 1);
}

static value fixnum_of(int negative, uint64_t absolute)
{
    return make_fixnum(negative ? 0 - absolute : absolute);
}

static value primitive_add(const value *x)
{
    value sum;

    check_fixnums(x);
    sum = x[0] + x[1];
    check_overflow((~(x[0] ^ x[1]) & (x[0] ^ sum) & SIGN) != 0);
    return sum;
}

static value primitive_subtract(const value *x)
{
    value difference;

    check_fixnums(x);
    difference = x[0] - x[1];
    check_overflow(((x[0] ^ x[1]) & (x[0] ^ difference) & SIGN) != 0);
    return difference;
}

static value primitive_multiply(const value *x)
{
    int negative;
    uint64_t a;
    uint64_t b;

    check_fixnums(x);
    negative = ((x[0] ^ x[1]) & SIGN) != 0;
    a = magnitude(x[0]);
    b = magnitude(x[1]);
    /* The product of the magnitudes could wrap, so the test divides instead. */
    check_overflow(b != 0 && a > largest_magnitude(negative) / b);
    return (x[0] >> 3) * x[1];
}

static void check_divisor(const value *x)
{
    check_fixnums(x);
    if (x[1] == 0) {
        fail(ERROR_DIVISION_BY_ZERO);
    }
}

static value primitive_quotient(const value *x)
{
    int negative;
    uint64_t result;

    check_divisor(x);
    negative = ((x[0] ^ x[1]) & SIGN) != 0;
    result = magnitude(x[0]) / magnitude(x[1]);
    check_overflow(result > largest_magnitude(negative));
    return fixnum_of(negative, result);
}

/* The remainder has the sign of the dividend. */
static value primitive_remainder(const value *x)
{
    check_divisor(x);
    return fixnum_of((x[0] & SIGN) != 0, magnitude(x[0]) % magnitude(x[1]));
}

static value primitive_less(const value *x)
{
    check_fixnums(x);
    /* With their sign bits flipped, unsigned words are in the order of the signed numbers. */
    return truth_of((x[0] ^ SIGN) < (x[1] ^ SIGN));
}

/* Bits. */

static value primitive_bit_and(const value *x)
{
    check_fixnums(x);
    return x[0] & x[1];
}

static value primitive_bit_or(const value *x)
{
    check_fixnums(x);
    return x[0] | x[1];
}

/* A shift to the right that copies the sign bit in. */
static value shift_signed(value word, uint64_t count)
{
    return (word & SIGN) != 0 ? ~(~word >> count) : word >> count;
}

static uint64_t check_shift(const value *x)
{
    check_fixnum(x[0]);
    return check_below(x[1], 64, ERROR_SHIFT_RANGE);
}

static value primitive_shift_left(const value *x)
{
    uint64_t count = check_shift(x);
    value result = x[0] << count;

    check_overflow(shift_signed(result, count) != x[0]);
    return result;
}

static value primitive_shift_right(const value *x)
{
    uint64_t count = check_shift(x);

    return shift_signed(x[0], count) & ~TAG_MASK;
}

/* Strings, bytevectors and vectors. */

/* The index x into an object of this type, `object` being checked first. */
static uint64_t check_index(value object, enum type type, value x)
{
    check_type(object, type);
    return check_below(x, object_length(object), ERROR_INDEX_RANGE);
}

static value length_of(value object, enum type type)
{
    check_type(object, type);
    return make_fixnum(object_length(object));
}

static value primitive_string_length(const value *x)
{
    return length_of(x[0], TYPE_STRING);
}

static value primitive_string_byte(const value *x)
{
    uint64_t i = check_index(x[0], TYPE_STRING, x[1]);

    return make_fixnum(object_bytes(x[0])[i]);
}

static value primitive_bytes_to_string(const value *x)
{
    uint64_t length;
    uint64_t i;
    value string;

    check_type(x[0], TYPE_BYTES);
    length = check_below(x[1], object_length(x[0]) + 1, ERROR_VALUE_RANGE);
    for (i = 0; i < length; i++) {
        if (object_bytes(x[0])[i] > 127) {
            fail(ERROR_VALUE_RANGE);
        }
    }
    string = make_byte_object(TYPE_STRING, length);
    memcpy(object_bytes(string), object_bytes(x[0]), (size_t)length);
    return string;
}

/* No object is anywhere near as long as the largest fixnum: the heap refuses first. */
static uint64_t check_length(value x)
{
    return check_below(x, UINT64_MAX, ERROR_VALUE_RANGE);
}

static value primitive_bytes(const value *x)
{
    return make_byte_object(TYPE_BYTES, check_length(x[0]));
}

static value primitive_bytes_length(const value *x)
{
    return length_of(x[0], TYPE_BYTES);
}

static value primitive_bytes_get(const value *x)
{
    uint64_t i = check_index(x[0], TYPE_BYTES, x[1]);

    return make_fixnum(object_bytes(x[0])[i]);
}

static value primitive_bytes_set(const value *x)
{
    uint64_t i = check_index(x[0], TYPE_BYTES, x[1]);

    object_bytes(x[0])[i] = (unsigned char)check_below(x[2], 256, ERROR_VALUE_RANGE);
    return NIL;
}

static value primitive_vector(const value *x)
{
    return make_vector(check_length(x[0]));
}

static value primitive_vector_length(const value *x)
{
    return length_of(x[0], TYPE_VECTOR);
}

static value primitive_vector_get(const value *x)
{
    uint64_t i = check_index(x[0], TYPE_VECTOR, x[1]);

    return object_words(x[0])[i];
}

static value primitive_vector_set(const value *x)
{
    uint64_t i = check_index(x[0], TYPE_VECTOR, x[1]);

    object_words(x[0])[i] = x[2];
    return NIL;
}

/* Symbols. */

static value primitive_symbol(const value *x)
{
    check_type(x[0], TYPE_STRING);
    return intern(object_bytes(x[0]), (size_t)object_length(x[0]));
}

static value primitive_symbol_name(const value *x)
{
    check_type(x[0], TYPE_SYMBOL);
    return symbol_name(x[0]);
}

static const struct {
    const char *name;
    unsigned arity;
    primitive_function *function;
} primitives[] = {
    {"pair", 2, primitive_pair},
    {"first", 1, primitive_first},
    {"rest", 1, primitive_rest},
    {"pair?", 1, primitive_is_pair},
    {"identical?", 2, primitive_is_identical},
    {"symbol?", 1, primitive_is_symbol},
    {"string?", 1, primitive_is_string},
    {"bytes?", 1, primitive_is_bytes},
    {"vector?", 1, primitive_is_vector},
    {"integer?", 1, primitive_is_integer},
    {"+", 2, primitive_add},
    {"-", 2, primitive_subtract},
    {"*", 2, primitive_multiply},
    {"quotient", 2, primitive_quotient},
    {"remainder", 2, primitive_remainder},
    {"<", 2, primitive_less},
    {"bit-and", 2, primitive_bit_and},
    {"bit-or", 2, primitive_bit_or},
    {"shift-left", 2, primitive_shift_left},
    {"shift-right", 2, primitive_shift_right},
    {"string-length", 1, primitive_string_length},
    {"string-byte", 2, primitive_string_byte},
    {"bytes->string", 2, primitive_bytes_to_string},
    {"bytes", 1, primitive_bytes},
    {"bytes-length", 1, primitive_bytes_length},
    {"bytes-get", 2, primitive_bytes_get},
    {"bytes-set!", 3, primitive_bytes_set},
    {"vector", 1, primitive_vector},
    {"vector-length", 1, primitive_vector_length},
    {"vector-get", 2, primitive_vector_get},
    {"vector-set!", 3, primitive_vector_set},
    {"symbol", 1, primitive_symbol},
    {"symbol-name", 1, primitive_symbol_name},
};

void define_primitives(int check_overflow_too)
{
    size_t i;

    checking_overflow = check_overflow_too;
    truth = intern((const unsigned char *)"t", 1);
    for (i = 0; i < sizeof primitives / sizeof primitives[0]; i++) {
        define_primitive(primitives[i].name, primitives[i].arity, primitives[i].function);
    }
}
