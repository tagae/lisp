/*
 * The bootstrap interpreter: runs the compiler, which is written in Lisp-0, to produce the first
 * compiled compiler.
 *
 *   interpreter file... [-- argument...]
 *
 * It evaluates the top-level forms of each file in turn, and exits with status 0 unless the program
 * says otherwise. It reads all the files before it evaluates anything, so that nothing runs if
 * reading one of them fails. With no file it exits with status 2.
 *
 * Two checks, each on when its environment variable is set:
 *
 *   INTERPRETER_CHECK_OVERFLOW  stops at the first fixnum overflow, which Lisp-0 leaves undefined,
 *                               with `check: fixnum overflow` and status 50
 *   INTERPRETER_REPORT_HEAP     writes `heap: <bytes> bytes` to stderr at exit, however the program
 *                               ends: the most that the heap held, since nothing is freed
 *
 * Strict C99, standard library only, no compiler extensions.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "error.h"
#include "eval.h"
#include "heap.h"
#include "primitives.h"
#include "reader.h"
#include "system.h"

static void report_heap(void)
{
    fprintf(stderr, "heap: %llu bytes\n", (unsigned long long)heap_used());
}

static value read_forms_of(const char *path)
{
    value source = read_file(path);

    return read_source(object_bytes(source), (size_t)object_length(source));
}

int main(int argc, char **argv)
{
    int files = 0;
    int first_argument;
    value *sources;
    int i;

    while (1 + files < argc && strcmp(argv[1 + files], "--") != 0) {
        files++;
    }
    if (files == 0) {
        fprintf(stderr, "usage: interpreter file... [-- argument...]\n");
        return 2;
    }
    first_argument = 1 + files < argc ? 2 + files : argc;
    if (getenv("INTERPRETER_REPORT_HEAP") != NULL && atexit(report_heap) != 0) {
        return EXIT_FAILURE;
    }
    eval_init();
    define_primitives(getenv("INTERPRETER_CHECK_OVERFLOW") != NULL);
    define_system_primitives(argc - first_argument, argv + first_argument);

    sources = malloc((size_t)files * sizeof *sources);
    if (sources == NULL) {
        fail(ERROR_OUT_OF_MEMORY);
    }
    for (i = 0; i < files; i++) {
        sources[i] = read_forms_of(argv[1 + i]);
    }
    for (i = 0; i < files; i++) {
        value forms;

        for (forms = sources[i]; forms != NIL; forms = pair_rest(forms)) {
            evaluate(pair_first(forms));
        }
    }
    free(sources);
    return 0;
}
