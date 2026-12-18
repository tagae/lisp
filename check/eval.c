/*
 * Checks what the evaluator (interpreter/eval.c) does that a program cannot see, or that is its
 * own: that a loop leaves no frame behind, and how deep recursion can go. Each case evaluates the
 * forms of a source in turn and writes the value of the last one as text (see print.h), which it
 * compares with the expected text. The cases share their globals.
 *
 * The primitives are not those of the language, but a few that the cases need.
 *
 * Usage: check-eval, built and run by `make test` with every C compiler in COMPILERS.
 *
 * An error ends the process, so check/errors runs this program once for each source that fails:
 * `check-eval run SOURCE` evaluates it.
 */

#include "../interpreter/eval.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "../interpreter/heap.h"
#include "../interpreter/reader.h"
#include "../interpreter/symbol.h"
#include "print.h"

static int failures;

#define CHECK(condition) check(__LINE__, #condition, (condition))
#define CHECK_EVAL(source, expected) check_eval(__LINE__, source, expected)

static void check(int line, const char *condition, int holds) {
    if (!holds) {
        fprintf(stderr, "check/eval.c:%d: %s\n", line, condition);
        failures++;
    }
}

static value truth_of(int holds) { return holds ? intern((const unsigned char *)"t", 1) : NIL; }

static value test_pair(const value *x) { return make_pair(x[0], x[1]); }

static value test_first(const value *x) { return is_pair(x[0]) ? pair_first(x[0]) : NIL; }

static value test_rest(const value *x) { return is_pair(x[0]) ? pair_rest(x[0]) : NIL; }

static value test_zero(const value *x) { return truth_of(x[0] == make_fixnum(0)); }

static value test_down(const value *x) { return x[0] - make_fixnum(1); }

static void set_up(void) {
    eval_init();
    define_primitive("pair", 2, test_pair);
    define_primitive("first", 1, test_first);
    define_primitive("rest", 1, test_rest);
    define_primitive("zero?", 1, test_zero);
    define_primitive("down", 1, test_down);
}

static value run(const char *source) {
    value forms = read_source((const unsigned char *)source, strlen(source));
    value result = NIL;

    for (; forms != NIL; forms = pair_rest(forms)) {
        result = evaluate(pair_first(forms));
    }
    return result;
}

static void check_eval(int line, const char *source, const char *expected) {
    struct text text;

    print_value(&text, run(source));
    if (strcmp(text.data, expected) != 0) {
        fprintf(stderr, "check/eval.c:%d: got %s, expected %s\n", line, text.data, expected);
        failures++;
    }
}

/* Loops far longer than the depth allows, through every tail position. */
static void check_tail_calls(void) {
    uint64_t used;

    run("(def by-if (fn [n] (if (zero? n) 'done (by-if (down n)))))"
        "(def by-else (fn [n] (if n (if (zero? n) 'done (by-else (down n))))))"
        "(def by-cond (fn [n] (cond ((zero? n) 'done) (t (by-cond (down n))))))"
        "(def by-body (fn [n] n (if (zero? n) 'done (by-body (down n)))))"
        "(def by-clause (fn [n] (cond (t n (if (zero? n) 'done (by-clause (down n)))))))"
        "(def by-let (fn [n] (let [m n] m (if (zero? m) 'done (by-let (down m))))))"
        "(def by-and (fn [n] (if (zero? n) 'done (and t (by-and (down n))))))"
        "(def by-or (fn [n] (if (zero? n) 'done (or nil (by-or (down n))))))"
        "(def even (fn [n] (if (zero? n) 'even (odd (down n)))))"
        "(def odd (fn [n] (if (zero? n) 'odd (even (down n)))))");
    used = heap_used();
    /* The reader allocates the forms of each case, a few hundred bytes. */
    CHECK_EVAL("(by-if 1000000)", "done");
    CHECK_EVAL("(by-else 100000)", "done");
    CHECK_EVAL("(by-cond 100000)", "done");
    CHECK_EVAL("(by-body 100000)", "done");
    CHECK_EVAL("(by-clause 100000)", "done");
    CHECK_EVAL("(by-let 1000000)", "done");
    CHECK_EVAL("(by-and 100000)", "done");
    CHECK_EVAL("(by-or 100000)", "done");
    CHECK_EVAL("(even 100001)", "odd");
    /* A function with no `fn` in it leaves nothing on the heap. */
    CHECK(heap_used() - used < 4096);

    /* A quoted `fn` is data, not a form that could capture. */
    run("(def quoting (fn [n] (if (zero? n) '(fn) (quoting (down n)))))");
    used = heap_used();
    CHECK_EVAL("(quoting 100000)", "(fn)");
    CHECK(heap_used() - used < 4096);

    /* One that can capture keeps its bindings, and loops all the same. */
    CHECK_EVAL("(def collect (fn [n all]"
               "  (if (zero? n) all (collect (down n) (pair (fn [] n) all)))))"
               "(def some (collect 3 nil))"
               "(pair ((first some)) (pair ((first (rest some))) ((first (rest (rest some))))))",
               "(1 2 . 3)");
    CHECK_EVAL("(def spin (fn [n] (fn [] n) (if (zero? n) 'done (spin (down n)))))"
               "(spin 100000)",
               "done");
    /* A tail call from a function that can capture to one that cannot, and back. */
    CHECK_EVAL("(def plain (fn [n] (if (zero? n) 'done (holding (down n)))))"
               "(def holding (fn [n] (if (zero? n) (fn [] n) (plain (down n)))))"
               "(plain 100000)",
               "done");
}

static void check_depth(void) {
    /* Recursion that is not in tail position, close to the limit. */
    CHECK_EVAL("(def count (fn [n] (if (zero? n) 'done (let [] (count (down n)) 'done))))"
               "(def dig (fn [n] (if (zero? n) 'done (let [x (dig (down n))] x))))"
               "(pair (count 7000) (dig 7000))",
               "(done . done)");
}

int main(int argc, char **argv) {
    set_up();
    if (argc == 3 && strcmp(argv[1], "run") == 0) {
        run(argv[2]);
        return 0;
    }
    if (argc > 1) {
        return 2;
    }
    check_tail_calls();
    check_depth();
    if (failures > 0) {
        fprintf(stderr, "check-eval: %d failed\n", failures);
        return 1;
    }
    return 0;
}
