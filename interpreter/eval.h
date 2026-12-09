/*
 * The evaluator.
 *
 * A symbol is a variable: the innermost local one of its name, and else the global one, which must
 * be defined. A list is a special form, if its first element names one, and else a call. Any other
 * value, `nil` included, is itself. `t` is a global whose value is `t`.
 *
 * The special forms, where `...` is any number of expressions and `else` is optional:
 *
 *   (quote datum)                 (let ((name value) ...) body ...)
 *   (if test then else)           (cond (test body ...) ...)
 *   (fn (name ...) body ...)      (do expression ...)
 *   (def name value)              (and expression ...)
 *   (set! name value)             (or expression ...)
 *
 * `nil` is the only false value. The bodies of `fn` and `let` and of the clauses of `cond` are
 * implicit `do`s, and an empty one gives `nil`, as do `(do)`, `(or)`, a `cond` of which no clause
 * matches and an `if` without the branch that it takes. `(and)` is `t`. `def` and `set!` give
 * `nil`. The bindings of a `let` do not see each other.
 *
 * Evaluation is left to right. A call evaluates its operator, then its operands, then checks that
 * the operator is a function and takes that many arguments. A `set!` evaluates its value, then
 * checks that the global is defined. A function has a fixed number of parameters.
 *
 * Tail calls are proper: a call in tail position takes no more stack. The tail positions are the
 * last expression of a body, of `do`, of `and` and of `or`, and both branches of `if`.
 *
 * Of what is wrong in the source, only a special form with a part missing, one too many, or
 * something else where a name or a list belongs is `malformed special form`, and only if it is
 * evaluated. The compiler checks for the rest (a reserved or repeated name, a `def` that is not at
 * top level or of a defined name, a `set!` of a local or of a primitive): what this evaluator does
 * with such a program is undefined.
 */

#ifndef EVAL_H
#define EVAL_H

#include "object.h"

/*
 * How deeply evaluation may recurse: one level more is `stack overflow`. A level is the evaluation
 * of a list that is not in tail position. Portable C cannot tell when its stack is about to run
 * out, so the limit has to be reached first, with whichever compiler built the interpreter: tcc's
 * frames are the largest, and 10000 levels of them overflow the usual 8 MB stack.
 */
#define EVAL_MAX_DEPTH 8000

/* A primitive gets its arguments, as many as its arity, and returns its value. */
typedef value primitive_function(const value *arguments);

/* Sets up the special forms and `t`. To be called once, before anything else here. */
void eval_init(void);

/* Defines the global of this name as a primitive. */
void define_primitive(const char *name, unsigned arity, primitive_function *function);

/* Evaluates a form at top level. */
value evaluate(value form);

#endif
