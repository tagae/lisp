/*
 * The heap: a sequence of 64-bit words that only grows. Nothing is ever freed. It is obtained from
 * the host in blocks as it fills, so that no host has to grant it at once.
 *
 * A reference into the heap is a byte offset from its start, always a multiple of 8, never a C
 * pointer: that way a reference fits in a word with a tag in its low bits, without `uintptr_t`,
 * which C99 makes optional.
 */

#ifndef HEAP_H
#define HEAP_H

#include <stdint.h>

/*
 * Allocates `words` words, at least one, all zero, and returns their offset. Fails with `out of
 * memory`.
 */
uint64_t heap_allocate(uint64_t words);

/*
 * The address of the word at an offset. The words of one allocation are contiguous from there, and
 * the address stays valid for as long as the program runs.
 */
uint64_t *heap_at(uint64_t offset);

/* The bytes of the heap in use, the gaps that block boundaries leave included. */
uint64_t heap_used(void);

#endif
