/*
 * The primitives on the system (see system.h), with the C standard library.
 *
 * Strict C99, standard library only, no compiler extensions.
 */

#include "system.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "error.h"
#include "eval.h"
#include "primitives.h"

static int argument_total;
static char **argument_strings;

/* Reads to the end, without asking for the size first: not every file can tell. */
value read_file(const char *path) {
    FILE *file = fopen(path, "rb");
    unsigned char *buffer = NULL;
    size_t capacity = 0;
    size_t length = 0;
    value bytes;

    if (file == NULL) {
        fail(ERROR_CANNOT_READ);
    }
    do {
        if (length == capacity) {
            capacity = capacity == 0 ? 65536 : capacity * 2;
            buffer = realloc(buffer, capacity);
            if (buffer == NULL) {
                fail(ERROR_OUT_OF_MEMORY);
            }
        }
        length += fread(buffer + length, 1, capacity - length, file);
    } while (!feof(file) && !ferror(file));
    if (ferror(file)) {
        fail(ERROR_CANNOT_READ);
    }
    fclose(file);
    bytes = make_byte_object(TYPE_BYTES, length);
    memcpy(object_bytes(bytes), buffer, length);
    free(buffer);
    return bytes;
}

/*
 * The string as C wants a file name: with a NUL at its end. One that holds a NUL names no file, and
 * so fails with `error`.
 */
static const char *path_of(value string, enum error error) {
    size_t length = (size_t)object_length(string);
    value path = make_byte_object(TYPE_BYTES, length + 1);

    if (memchr(object_bytes(string), 0, length) != NULL) {
        fail(error);
    }
    memcpy(object_bytes(path), object_bytes(string), length);
    return (const char *)object_bytes(path);
}

static value primitive_read_file(const value *x) {
    check_type(x[0], TYPE_STRING);
    return read_file(path_of(x[0], ERROR_CANNOT_READ));
}

static value primitive_write_file(const value *x) {
    size_t length;
    FILE *file;

    check_type(x[0], TYPE_STRING);
    check_type(x[1], TYPE_BYTES);
    length = (size_t)object_length(x[1]);
    file = fopen(path_of(x[0], ERROR_CANNOT_WRITE), "wb");
    if (file == NULL || fwrite(object_bytes(x[1]), 1, length, file) != length ||
        fclose(file) != 0) {
        fail(ERROR_CANNOT_WRITE);
    }
    return NIL;
}

static value primitive_write(const value *x) {
    uint64_t number = check_below(x[0], 3, ERROR_VALUE_RANGE);
    FILE *stream;
    size_t length;

    if (number == 0) {
        fail(ERROR_VALUE_RANGE);
    }
    check_type(x[1], TYPE_BYTES);
    stream = number == 1 ? stdout : stderr;
    length = (size_t)object_length(x[1]);
    /* Flushed each time, so that the two streams keep the order of the writes. */
    if (fwrite(object_bytes(x[1]), 1, length, stream) != length || fflush(stream) != 0) {
        fail(ERROR_WRITE_FAILED);
    }
    return NIL;
}

static value argument_string(const char *argument) {
    size_t length = strlen(argument);
    value string = make_byte_object(TYPE_STRING, length);
    size_t i;

    for (i = 0; i < length; i++) {
        if ((unsigned char)argument[i] > 127) {
            fail(ERROR_NON_ASCII);
        }
        object_bytes(string)[i] = (unsigned char)argument[i];
    }
    return string;
}

static value primitive_arguments(const value *x) {
    value list = NIL;
    int i;

    (void)x;
    for (i = argument_total - 1; i >= 0; i--) {
        list = make_pair(argument_string(argument_strings[i]), list);
    }
    return list;
}

static value primitive_exit(const value *x) {
    exit((int)check_below(x[0], 256, ERROR_VALUE_RANGE));
    return NIL; /* Never reached, but tcc on Linux does not know that exit does not return. */
}

void define_system_primitives(int argument_count, char **argument_values) {
    argument_total = argument_count;
    argument_strings = argument_values;
    define_primitive("read-file", 1, primitive_read_file);
    define_primitive("write-file", 2, primitive_write_file);
    define_primitive("write", 2, primitive_write);
    define_primitive("arguments", 0, primitive_arguments);
    define_primitive("exit", 1, primitive_exit);
}
