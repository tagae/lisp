/*
 * Checks the heap, the object model and the symbols (interpreter/heap.c, object.c and symbol.c).
 *
 * Usage: check-object, built and run by `make test` with every C compiler in COMPILERS.
 *
 * An error ends the process, so check/errors runs this program once for each error that it checks:
 * `check-object fail STATUS` reports the error of that status, and `check-object exhaust-bytes`,
 * `exhaust-vector` and `exhaust-object` ask for more than the heap can hold.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "../interpreter/error.h"
#include "../interpreter/heap.h"
#include "../interpreter/object.h"
#include "../interpreter/symbol.h"

static int failures;

#define CHECK(condition) check(__LINE__, #condition, (condition))

static void check(int line, const char *condition, int holds)
{
    if (!holds) {
        fprintf(stderr, "check/object.c:%d: %s\n", line, condition);
        failures++;
    }
}

static value symbol(const char *name)
{
    return intern((const unsigned char *)name, strlen(name));
}

static void check_values(void)
{
    CHECK(NIL == 2);
    CHECK(make_fixnum(0) == 0);
    CHECK(make_fixnum(5) == 40);
    CHECK(make_fixnum((uint64_t)-1) == (uint64_t)-8);
    /* A fixnum wraps at 61 bits. */
    CHECK(make_fixnum(UINT64_C(1) << 61) == 0);
    CHECK(is_fixnum(make_fixnum(5)));
    CHECK(!is_fixnum(NIL));
    CHECK(!is_pair(NIL));
    CHECK(!is_pair(make_fixnum(1)));
    CHECK(!has_type(NIL, TYPE_STRING));
    CHECK(!has_type(make_fixnum(2), TYPE_STRING));
}

static void check_pairs(void)
{
    value pair = make_pair(make_fixnum(1), NIL);

    CHECK((pair & TAG_MASK) == TAG_PAIR);
    CHECK(is_pair(pair));
    CHECK(!has_type(pair, TYPE_SYMBOL));
    CHECK(pair_first(pair) == make_fixnum(1));
    CHECK(pair_rest(pair) == NIL);
    CHECK(make_pair(make_fixnum(1), NIL) != pair);
}

static void check_pair_size(void)
{
    uint64_t before;

    make_pair(NIL, NIL);
    before = heap_used();
    make_pair(NIL, NIL);
    CHECK(heap_used() - before == 16);
}

static void check_byte_objects(void)
{
    uint64_t length;

    for (length = 0; length <= 17; length++) {
        value bytes = make_byte_object(TYPE_BYTES, length);
        uint64_t padded = (length + 7) / 8 * 8;
        uint64_t i;

        CHECK((bytes & TAG_MASK) == TAG_OBJECT);
        CHECK(has_type(bytes, TYPE_BYTES));
        CHECK(!has_type(bytes, TYPE_STRING));
        CHECK(object_length(bytes) == length);
        CHECK(*heap_at(bytes & ~TAG_MASK) == ((length << 8) | 3));
        for (i = 0; i < padded; i++) {
            CHECK(object_bytes(bytes)[i] == 0);
        }
    }
    CHECK(has_type(make_byte_object(TYPE_STRING, 1), TYPE_STRING));
}

static void check_vectors(void)
{
    value vector = make_vector(3);

    CHECK(has_type(vector, TYPE_VECTOR));
    CHECK(object_length(vector) == 3);
    CHECK(object_words(vector)[0] == NIL);
    CHECK(object_words(vector)[2] == NIL);
    CHECK(object_length(make_vector(0)) == 0);
}

/* Allocations of all sizes, within a block and over several, do not overlap. */
static void check_growth(void)
{
    static const uint64_t sizes[] = {1, 100000, 131070, 131071, 131072, 400000, 3, 50000, 90000};
    value vectors[sizeof sizes / sizeof sizes[0]];
    size_t count = sizeof sizes / sizeof sizes[0];
    size_t n;
    uint64_t i;

    for (n = 0; n < count; n++) {
        vectors[n] = make_vector(sizes[n]);
        for (i = 0; i < sizes[n]; i++) {
            object_words(vectors[n])[i] = make_fixnum(n);
        }
    }
    for (n = 0; n < count; n++) {
        uint64_t wrong = 0;

        CHECK(object_length(vectors[n]) == sizes[n]);
        for (i = 0; i < sizes[n]; i++) {
            wrong += object_words(vectors[n])[i] != make_fixnum(n);
        }
        CHECK(wrong == 0);
    }
}

static void check_symbols(void)
{
    unsigned char name[] = "abc";
    value abc = intern(name, 3);
    value empty = intern(NULL, 0);
    char other[16];
    int i;

    CHECK(has_type(abc, TYPE_SYMBOL));
    CHECK(symbol("abc") == abc);
    CHECK(symbol("abd") != abc);
    CHECK(symbol("ab") != abc);
    CHECK(has_type(empty, TYPE_SYMBOL));
    CHECK(symbol("") == empty);
    CHECK(has_type(symbol("nil"), TYPE_SYMBOL));
    CHECK(symbol("nil") != NIL);

    /* The name is a copy of what was interned. */
    name[0] = 'x';
    CHECK(symbol("abc") == abc);
    CHECK(symbol_name(abc) == symbol_name(abc));
    CHECK(has_type(symbol_name(abc), TYPE_STRING));
    CHECK(object_length(symbol_name(abc)) == 3);
    CHECK(memcmp(object_bytes(symbol_name(abc)), "abc", 3) == 0);

    CHECK(symbol_global(abc) == UNBOUND);
    symbol_set_global(abc, NIL);
    CHECK(symbol_global(abc) == NIL);

    /* More symbols than buckets, so that buckets hold several. */
    for (i = 0; i < 10000; i++) {
        snprintf(other, sizeof other, "s%d", i);
        symbol_set_global(symbol(other), make_fixnum((uint64_t)i));
    }
    for (i = 0; i < 10000; i++) {
        snprintf(other, sizeof other, "s%d", i);
        CHECK(symbol_global(symbol(other)) == make_fixnum((uint64_t)i));
    }
    CHECK(symbol("abc") == abc);
}

int main(int argc, char **argv)
{
    if (argc == 3 && strcmp(argv[1], "fail") == 0) {
        fail((enum error)atoi(argv[2]));
    }
    if (argc == 2 && strcmp(argv[1], "exhaust-bytes") == 0) {
        make_byte_object(TYPE_BYTES, UINT64_C(1) << 60);
    }
    if (argc == 2 && strcmp(argv[1], "exhaust-vector") == 0) {
        make_vector(UINT64_C(1) << 60);
    }
    if (argc == 2 && strcmp(argv[1], "exhaust-object") == 0) {
        make_object(TYPE_VECTOR, 0, UINT64_MAX);
    }
    if (argc > 1) {
        return 2;
    }
    check_values();
    check_pairs();
    check_pair_size();
    check_byte_objects();
    check_vectors();
    check_growth();
    check_symbols();
    if (failures > 0) {
        fprintf(stderr, "check-object: %d failed\n", failures);
        return 1;
    }
    return 0;
}
