/*
 * Checks the evaluator (interpreter/eval.c). Each case evaluates the forms of a source in turn and
 * writes the value of the last one as text (see print.h), which it compares with the expected text.
 * The cases share their globals.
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

static value test_same(const value *x) { return truth_of(x[0] == x[1]); }

static value test_zero(const value *x) { return truth_of(x[0] == make_fixnum(0)); }

static value test_down(const value *x) { return x[0] - make_fixnum(1); }

/* Writes its argument on a line of its own, and returns it: the cases of order watch it. */
static value test_emit(const value *x) {
    struct text text;

    print_value(&text, x[0]);
    printf("%s\n", text.data);
    fflush(stdout);
    return x[0];
}

/* The last value that `note` was given comes first. */
static value test_note(const value *x) {
    value notes = intern((const unsigned char *)"notes", 5);

    symbol_set_global(notes, make_pair(x[0], symbol_global(notes)));
    return x[0];
}

static value test_forget_notes(const value *x) {
    (void)x;
    symbol_set_global(intern((const unsigned char *)"notes", 5), NIL);
    return NIL;
}

static void set_up(void) {
    eval_init();
    define_primitive("pair", 2, test_pair);
    define_primitive("first", 1, test_first);
    define_primitive("rest", 1, test_rest);
    define_primitive("same?", 2, test_same);
    define_primitive("zero?", 1, test_zero);
    define_primitive("down", 1, test_down);
    define_primitive("emit", 1, test_emit);
    define_primitive("note", 1, test_note);
    define_primitive("forget-notes", 0, test_forget_notes);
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

static void check_atoms_and_quote(void) {
    CHECK_EVAL("5", "5");
    CHECK_EVAL("-5", "-5");
    CHECK_EVAL("\"s\"", "\"s\"");
    CHECK_EVAL("nil", "()");
    CHECK_EVAL("()", "()");
    CHECK_EVAL("t", "t");
    CHECK_EVAL("'a", "a");
    CHECK_EVAL("'(a (b 1) \"c\")", "(a (b 1) \"c\")");
    CHECK_EVAL("pair", "fn");
    /* Each literal is one object, and no other literal is it. */
    CHECK_EVAL("(def s (fn [] \"s\")) (same? (s) (s))", "t");
    CHECK_EVAL("(def l (fn [] '(1))) (same? (l) (l))", "t");
    CHECK_EVAL("(same? \"s\" \"s\")", "()");
    CHECK_EVAL("(same? '(1) '(1))", "()");
}

static void check_conditionals(void) {
    CHECK_EVAL("(if t 1 2)", "1");
    CHECK_EVAL("(if nil 1 2)", "2");
    CHECK_EVAL("(if 0 1 2)", "1");
    CHECK_EVAL("(if \"\" 1 2)", "1");
    CHECK_EVAL("(if nil 1)", "()");
    CHECK_EVAL("(if t 1)", "1");
    /* The branch that is not taken is not evaluated. */
    CHECK_EVAL("(if t 1 (undefined))", "1");

    CHECK_EVAL("(cond)", "()");
    CHECK_EVAL("(cond (nil 1))", "()");
    CHECK_EVAL("(cond (nil 1) (t 2) (t 3))", "2");
    CHECK_EVAL("(cond (nil (undefined)) (7 3))", "3");

    CHECK_EVAL("(and)", "t");
    CHECK_EVAL("(and 1)", "1");
    CHECK_EVAL("(and 1 2 3)", "3");
    CHECK_EVAL("(and 1 nil (undefined))", "()");
    CHECK_EVAL("(or)", "()");
    CHECK_EVAL("(or nil)", "()");
    CHECK_EVAL("(or nil 2 (undefined))", "2");
    CHECK_EVAL("(or nil nil 3)", "3");
}

static void check_variables(void) {
    CHECK_EVAL("(def x 1)", "()");
    CHECK_EVAL("x", "1");
    /* A function can refer to a global that is defined later. */
    CHECK_EVAL("(def f (fn [] later)) (def later 3) (f)", "3");

    CHECK_EVAL("(let [] 1)", "1");
    CHECK_EVAL("(let [a 1 b 2] (pair a b))", "(1 . 2)");
    /* A binding sees those before it, and hides one of its name. */
    CHECK_EVAL("(def y 'global) (let [y 'local z y] z)", "local");
    CHECK_EVAL("(let [z y y 'local] z)", "global");
    CHECK_EVAL("(let [a 1 a (pair a a)] a)", "(1 . 1)");
    CHECK_EVAL("(let [a 1 f (fn [] a) a 2] (pair (f) a))", "(1 . 2)");
    CHECK_EVAL("(def f (fn [y] (let [y 'inner z y] (pair y z)))) (f 'outer)", "(inner . inner)");
    CHECK_EVAL("(let [a 1] (let [a 2] a) a)", "1");
    CHECK_EVAL("(let [x 'local] x)", "local");
    CHECK_EVAL("(let [pair first] (pair '(9)))", "9");
}

static void check_functions(void) {
    CHECK_EVAL("((fn [] 1))", "1");
    CHECK_EVAL("((fn [a b] b a) 1 2)", "1");
    CHECK_EVAL("((fn [f] (f 1 2)) pair)", "(1 . 2)");
    CHECK_EVAL("(def apply1 (fn [f x] (f x))) (apply1 (fn [a] (pair a a)) 1)", "(1 . 1)");
    CHECK_EVAL("(def make (fn [a] (fn [b] (pair a b))))"
               "(def one (make 1)) (def two (make 2)) (pair (one 3) (two 4))",
               "((1 . 3) 2 . 4)");
    /* A closure keeps the bindings of a `let`, in a function and at top level. */
    CHECK_EVAL("(def f (fn [] (let [a 'kept] (fn [] a)))) (def g (f)) (f) (g)", "kept");
    CHECK_EVAL("(def h (let [a 'top] (fn [] a))) (h)", "top");
    CHECK_EVAL("(def three (fn [a] (fn [b] (fn [] (pair a b))))) (((three 1) 2))", "(1 . 2)");
    /* Arguments that wait while another call is made. */
    CHECK_EVAL("(def id (fn [x] x)) (pair (id 1) (pair (id 2) (id 3)))", "(1 2 . 3)");
    /* Bindings that wait while the next value of a `let` is computed. */
    CHECK_EVAL("(def f (fn [x] (let [a (id x) b (let [c 'c] (id c)) d (id x)]"
               "  (pair a (pair b d))))) (f 'x)",
               "(x c . x)");
    /* What a `let` that is not in tail position bound is gone after it. */
    CHECK_EVAL("(def f (fn [a] (let [a 2] a) a)) (f 1)", "1");
    /* A name in place of the parameters takes all the arguments, as a list. */
    CHECK_EVAL("((fn all all))", "()");
    CHECK_EVAL("((fn all all) 1 (pair 2 3) 4)", "(1 (2 . 3) 4)");
    CHECK_EVAL("(def f (fn all (fn [] all))) ((f 1 2))", "(1 2)");
    CHECK_EVAL("(def f (fn all (if (first all) (f nil 'b) (rest all)))) (f 'a)", "(b)");
}

static void check_bodies(void) {
    /* The value of a body is that of its last expression. */
    CHECK_EVAL("((fn [] 1 2))", "2");
    CHECK_EVAL("(let [] 1 2)", "2");
    CHECK_EVAL("(let [a 1] a 2)", "2");
    CHECK_EVAL("(cond (t 1 2))", "2");
    CHECK_EVAL("(cond (nil 1 2) (3 4 5))", "5");
    /* All of them see the parameters and the bindings. */
    CHECK_EVAL("((fn [a] a (pair a a)) 1)", "(1 . 1)");
    CHECK_EVAL("(let [a 1] a (pair a a))", "(1 . 1)");
    /* A function that takes all its arguments has a body as well. */
    CHECK_EVAL("((fn all 1 all) 2 3)", "(2 3)");
}

static void check_order(void) {
    CHECK_EVAL("(def notes nil)", "()");
    CHECK_EVAL("((let [] (note 'f) pair) (note 1) (note 2)) notes", "(2 1 f)");
    CHECK_EVAL("(forget-notes) ((fn [] (note 1) (note 2))) notes", "(2 1)");
    CHECK_EVAL("(forget-notes) (let [] (note 1) (note 2)) notes", "(2 1)");
    CHECK_EVAL("(forget-notes) (let [a (note 1)] (note 2) (note 3)) notes", "(3 2 1)");
    CHECK_EVAL("(forget-notes) (cond ((note nil) 0) (t (note 1) (note 2))) notes", "(2 1 ())");
    CHECK_EVAL("(forget-notes) (let [a (note 1) b (note 2)] (note 3)) notes", "(3 2 1)");
    CHECK_EVAL("(forget-notes) (and (note 1) (note nil) (note 3)) notes", "(() 1)");
    CHECK_EVAL("(forget-notes) (or (note nil) (note 2) (note 3)) notes", "(2 ())");
    CHECK_EVAL("(forget-notes) (cond ((note nil) (note 1)) ((note 2) (note 3))) notes", "(3 2 ())");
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
    check_atoms_and_quote();
    check_conditionals();
    check_variables();
    check_functions();
    check_bodies();
    check_order();
    check_tail_calls();
    check_depth();
    if (failures > 0) {
        fprintf(stderr, "check-eval: %d failed\n", failures);
        return 1;
    }
    return 0;
}
