/*
 * The heap (see heap.h).
 *
 * The offsets are divided into blocks of one size, and a table gives the address of each. An
 * allocation that does not fit in what is left of the current block starts a new one. One that is
 * larger than a block gets several at once, as a single piece of memory with an entry in the table
 * for each: its words are then contiguous, like those of any other allocation.
 *
 * Strict C99, standard library only, no compiler extensions.
 */

#include <stdlib.h>

#include "error.h"
#include "heap.h"

#define BLOCK_WORDS (((uint64_t)1) << 17) /* 1 MiB */
#define MAX_BLOCKS (((uint64_t)1) << 14) /* 16 GiB in all */

static uint64_t *blocks[MAX_BLOCKS];
static uint64_t block_count;
static uint64_t next_word; /* The first free word. */
static uint64_t end_word; /* The end of the memory that the first free word is in. */

/* Moves to new blocks, as many as `words` words need. */
static void grow(uint64_t words)
{
    uint64_t count = words / BLOCK_WORDS + (words % BLOCK_WORDS != 0);
    uint64_t *memory;
    uint64_t i;

    if (count > MAX_BLOCKS - block_count) {
        fail(ERROR_OUT_OF_MEMORY);
    }
    memory = calloc((size_t)(count * BLOCK_WORDS), sizeof *memory);
    if (memory == NULL) {
        fail(ERROR_OUT_OF_MEMORY);
    }
    next_word = block_count * BLOCK_WORDS;
    for (i = 0; i < count; i++) {
        blocks[block_count++] = memory + i * BLOCK_WORDS;
    }
    end_word = block_count * BLOCK_WORDS;
}

uint64_t heap_allocate(uint64_t words)
{
    uint64_t offset;

    if (words > end_word - next_word) {
        grow(words);
    }
    offset = next_word * 8;
    next_word += words;
    return offset;
}

uint64_t *heap_at(uint64_t offset)
{
    uint64_t word = offset / 8;

    return blocks[word / BLOCK_WORDS] + word % BLOCK_WORDS;
}

uint64_t heap_used(void)
{
    return next_word * 8;
}
