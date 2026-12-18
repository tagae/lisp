/*
 * The primitives of Lisp-0 that deal with the system. Each takes the kernel first, the value `k`
 * that stands for the right to do so: no primitive gives it and no source can write it, so a
 * program has it only from whoever called its `main`.
 *
 *   (read-file k s)     the contents of the file that the string s names, as a new bytevector
 *   (write-file k s b)  creates the file, or empties it, and writes the bytevector b to it
 *   (write k d b)       writes b to the descriptor d, 1 (stdout) or 2 (stderr), at once
 *   (exit k n)          ends the program with the status n, from 0 to 255
 *
 * `write-file` and `write` give `nil`. Each succeeds completely or fails with an error: it never
 * returns an error value.
 */

#ifndef SYSTEM_H
#define SYSTEM_H

#include "object.h"

/* Defines these primitives. */
void define_system_primitives(void);

/* The kernel, for the program's `main`. */
value make_kernel(void);

/* The strings, as a list. A byte above 127 in one of them is `non-ASCII byte`. */
value make_string_list(int count, char **strings);

/* A new bytevector with the contents of the file. Fails with `cannot read file`. */
value read_file(const char *path);

#endif
