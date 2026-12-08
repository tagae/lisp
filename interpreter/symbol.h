/*
 * Symbols are interned: there is one for each name, so that identity compares them. Each also holds
 * the value of the global variable that it names.
 */

#ifndef SYMBOL_H
#define SYMBOL_H

#include <stdlib.h> /* size_t */

#include "object.h"

/* The symbol of this name. The bytes are copied, and may be NULL if the length is 0. */
value intern(const unsigned char *name, size_t length);

/* The name, as a string: the same one every time, and one that nothing else gives. */
value symbol_name(value symbol);

/* The value of the global variable, which is UNBOUND until it is set. */
value symbol_global(value symbol);
void symbol_set_global(value symbol, value x);

#endif
