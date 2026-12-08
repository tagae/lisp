/*
 * The symbol table (see symbol.h).
 *
 * A symbol is a header, its name, the value of its global variable and the next symbol of its
 * bucket. The table hashes names by their contents, never by address. It has a fixed number of
 * buckets, which a program of any plausible size does not fill.
 *
 * Strict C99, standard library only, no compiler extensions.
 */

#include <string.h>

#include "symbol.h"

#define BUCKETS 4096

/* The words of a symbol, after its header. */
enum { NAME, GLOBAL, NEXT, SYMBOL_WORDS };

/* The first symbol of each bucket. 0, which is not a symbol, ends a bucket. */
static value table[BUCKETS];

/* FNV-1a. */
static size_t bucket_of(const unsigned char *name, size_t length)
{
    uint64_t hash = UINT64_C(14695981039346656037);
    size_t i;

    for (i = 0; i < length; i++) {
        hash = (hash ^ name[i]) * UINT64_C(1099511628211);
    }
    return (size_t)(hash % BUCKETS);
}

static int is_named(value symbol, const unsigned char *name, size_t length)
{
    value string = symbol_name(symbol);

    return object_length(string) == length &&
           (length == 0 || memcmp(object_bytes(string), name, length) == 0);
}

value intern(const unsigned char *name, size_t length)
{
    size_t bucket = bucket_of(name, length);
    value symbol;
    value string;

    for (symbol = table[bucket]; symbol != 0; symbol = object_words(symbol)[NEXT]) {
        if (is_named(symbol, name, length)) {
            return symbol;
        }
    }
    string = make_byte_object(TYPE_STRING, length);
    if (length > 0) {
        memcpy(object_bytes(string), name, length);
    }
    symbol = make_object(TYPE_SYMBOL, 0, SYMBOL_WORDS);
    object_words(symbol)[NAME] = string;
    object_words(symbol)[GLOBAL] = UNBOUND;
    object_words(symbol)[NEXT] = table[bucket];
    table[bucket] = symbol;
    return symbol;
}

value symbol_name(value symbol)
{
    return object_words(symbol)[NAME];
}

value symbol_global(value symbol)
{
    return object_words(symbol)[GLOBAL];
}

void symbol_set_global(value symbol, value x)
{
    object_words(symbol)[GLOBAL] = x;
}
