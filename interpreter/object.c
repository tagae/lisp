/*
 * The object model (see object.h).
 *
 * Strict C99, standard library only, no compiler extensions.
 */

#include "heap.h"
#include "object.h"

/* The words of an object, from its start: its tag is not part of its offset. */
static value *words_of(value x)
{
    return heap_at(x & ~TAG_MASK);
}

value make_fixnum(uint64_t number)
{
    return number << 3;
}

int is_fixnum(value x)
{
    return (x & TAG_MASK) == TAG_FIXNUM;
}

int is_pair(value x)
{
    return (x & TAG_MASK) == TAG_PAIR;
}

int has_type(value x, enum type type)
{
    return (x & TAG_MASK) == TAG_OBJECT && (words_of(x)[0] & 0xFF) == (value)type;
}

value make_pair(value first, value rest)
{
    value pair = heap_allocate(2) | TAG_PAIR;

    words_of(pair)[0] = first;
    words_of(pair)[1] = rest;
    return pair;
}

value pair_first(value pair)
{
    return words_of(pair)[0];
}

value pair_rest(value pair)
{
    return words_of(pair)[1];
}

void pair_set_rest(value pair, value rest)
{
    words_of(pair)[1] = rest;
}

value make_object(enum type type, uint64_t length, uint64_t words)
{
    /* The header is one word more. The heap refuses long before that addition could wrap. */
    value object = heap_allocate(words < UINT64_MAX ? words + 1 : words) | TAG_OBJECT;

    words_of(object)[0] = (length << 8) | (value)type;
    return object;
}

value make_byte_object(enum type type, uint64_t length)
{
    return make_object(type, length, length / 8 + (length % 8 != 0));
}

value make_vector(uint64_t length)
{
    value vector = make_object(TYPE_VECTOR, length, length);
    value *elements = object_words(vector);
    uint64_t i;

    for (i = 0; i < length; i++) {
        elements[i] = NIL;
    }
    return vector;
}

uint64_t object_length(value object)
{
    return words_of(object)[0] >> 8;
}

value *object_words(value object)
{
    return words_of(object) + 1;
}

unsigned char *object_bytes(value object)
{
    return (unsigned char *)object_words(object);
}
