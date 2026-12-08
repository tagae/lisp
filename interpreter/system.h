/*
 * The primitives of Lisp-0 that deal with the system:
 *
 *   (read-file s)       the contents of the file that the string s names, as a new bytevector
 *   (write-file s b)    creates the file, or empties it, and writes the bytevector b to it
 *   (write stream b)    writes b to stdout (stream 1) or stderr (stream 2), at once
 *   (arguments)         the strings of the command line after `--`, as a list
 *   (exit n)            ends the program with the status n, from 0 to 255
 *
 * `write-file` and `write` give `nil`. Each succeeds completely or fails with an error: it never
 * returns an error value. A byte above 127 in an argument is `non-ASCII byte`.
 */

#ifndef SYSTEM_H
#define SYSTEM_H

#include "object.h"

/* Defines these primitives. The arguments are those that `arguments` lists, and must outlive it. */
void define_system_primitives(int argument_count, char **argument_values);

/* A new bytevector with the contents of the file. Fails with `cannot read file`. */
value read_file(const char *path);

#endif
