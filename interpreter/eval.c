/*
 * The evaluator (see eval.h): a walk of the forms as they were read, with nothing worked out ahead.
 * A variable is looked up each time.
 *
 * An environment is a chain of bindings, each a name, a value and the environment around it. `nil`
 * is the empty one. Nothing on the heap is freed, so a binding that nothing can capture goes on a
 * stack of its own instead, where it is popped: the bindings of a function whose body contains no
 * `fn` form, its parameters and those of its `let`s. They are popped on return and on a tail call.
 * All other bindings are on the heap. A closure therefore only ever holds bindings on the heap.
 *
 * Strict C99, standard library only, no compiler extensions.
 */

#include <string.h>

#include "error.h"
#include "eval.h"
#include "heap.h"
#include "symbol.h"

#define MAX_PRIMITIVES 64
#define MAX_ARGUMENTS (((size_t)1) << 18)
#define FRAME_WORDS (((size_t)3) << 18)

/* The special forms, and then the call, which is what a list is otherwise. */
enum form { QUOTE, IF, FN, DEF, SET, DO, LET, COND, AND, OR, CALL };

static const char *const special_names[CALL] = {"quote", "if", "fn",   "def", "set!",
                                                         "do",    "let", "cond", "and", "or"};

static value specials[CALL];
static value truth; /* The symbol `t`. */

/* The words of a binding. */
enum { NAME, VALUE, PARENT, BINDING_WORDS };

/* The tags of a reference to a binding. No program gets hold of one. */
enum { ON_HEAP = 1, ON_STACK = 5 };

/* The words of a function: its kind, then what its kind needs. */
enum { KIND, PARAMETERS, BODY, ENVIRONMENT, CAPTURING, CLOSURE_WORDS };
enum { PRIMITIVE_INDEX = KIND + 1, PRIMITIVE_WORDS };
enum { CLOSURE, PRIMITIVE };

struct primitive {
    unsigned arity;
    primitive_function *function;
};

static struct primitive primitives[MAX_PRIMITIVES];
static size_t primitive_count;

/* The arguments of the calls whose operands are being evaluated. */
static value arguments[MAX_ARGUMENTS];
static size_t argument_count;

/* The bindings that are not on the heap. */
static value frames[FRAME_WORDS];
static size_t frame_top;

static int depth;

/*
 * Where the evaluation of one level stands. What is in tail position does not recurse: it replaces
 * the expression, and the loop goes on.
 */
struct step {
    value x; /* The expression to go on with or, once done, its value. */
    value environment;
    int capturing; /* Whether new bindings go on the heap. */
    size_t frame_base; /* The top of the frame stack when this level started. */
    int done;
};

static value eval(value x, value environment, int capturing);

static value *binding_at(value environment)
{
    if ((environment & TAG_MASK) == ON_STACK) {
        return &frames[environment >> 3];
    }
    return heap_at(environment & ~TAG_MASK);
}

/* The environment with one binding more. */
static value bind(value environment, value name, value x, int capturing)
{
    value extended;
    value *binding;

    if (capturing) {
        extended = heap_allocate(BINDING_WORDS) | ON_HEAP;
    } else {
        if (FRAME_WORDS - frame_top < BINDING_WORDS) {
            fail(ERROR_STACK_OVERFLOW);
        }
        extended = ((value)frame_top << 3) | ON_STACK;
        frame_top += BINDING_WORDS;
    }
    binding = binding_at(extended);
    binding[NAME] = name;
    binding[VALUE] = x;
    binding[PARENT] = environment;
    return extended;
}

static value evaluate_atom(value x, value environment)
{
    value global;

    if (!has_type(x, TYPE_SYMBOL)) {
        return x;
    }
    while (environment != NIL) {
        const value *binding = binding_at(environment);

        if (binding[NAME] == x) {
            return binding[VALUE];
        }
        environment = binding[PARENT];
    }
    global = symbol_global(x);
    if (global == UNBOUND) {
        fail(ERROR_UNBOUND_VARIABLE);
    }
    return global;
}

static void finish(struct step *step, value result)
{
    step->x = result;
    step->done = 1;
}

/* Evaluates all of a body but its last expression, which is left to the loop. */
static void enter_body(struct step *step, value body)
{
    if (body == NIL) {
        finish(step, NIL);
        return;
    }
    for (; pair_rest(body) != NIL; body = pair_rest(body)) {
        eval(pair_first(body), step->environment, step->capturing);
    }
    step->x = pair_first(body);
}

/* Fails unless `x` is a list of at least `least` and at most `most` elements. */
static void check_parts(value x, unsigned least, unsigned most)
{
    unsigned count = 0;

    for (; is_pair(x) && count <= most; x = pair_rest(x)) {
        count++;
    }
    if (x != NIL || count < least || count > most) {
        fail(ERROR_MALFORMED_FORM);
    }
}

/* For a form that needs a first part, and takes any number after it. */
static void check_pair(value x)
{
    if (!is_pair(x)) {
        fail(ERROR_MALFORMED_FORM);
    }
}

static void check_list(value x)
{
    if (x != NIL && !is_pair(x)) {
        fail(ERROR_MALFORMED_FORM);
    }
}

static void check_name(value x)
{
    if (!has_type(x, TYPE_SYMBOL)) {
        fail(ERROR_MALFORMED_FORM);
    }
}

static value second(value list)
{
    return pair_first(pair_rest(list));
}

/* Whether evaluating the expression can make a closure: whether a `fn` form is anywhere in it. */
static int has_fn(value x)
{
    if (!is_pair(x) || pair_first(x) == specials[QUOTE]) {
        return 0;
    }
    if (pair_first(x) == specials[FN]) {
        return 1;
    }
    for (; is_pair(x); x = pair_rest(x)) {
        if (has_fn(pair_first(x))) {
            return 1;
        }
    }
    return 0;
}

static value make_closure(value operands, value environment)
{
    value closure;
    value parameters;
    value body;
    value x;
    int capturing = 0;

    check_pair(operands);
    parameters = pair_first(operands);
    body = pair_rest(operands);
    check_list(parameters);
    for (x = parameters; x != NIL; x = pair_rest(x)) {
        check_name(pair_first(x));
    }
    for (x = body; x != NIL && !capturing; x = pair_rest(x)) {
        capturing = has_fn(pair_first(x));
    }
    closure = make_object(TYPE_FUNCTION, 0, CLOSURE_WORDS);
    object_words(closure)[KIND] = CLOSURE;
    object_words(closure)[PARAMETERS] = parameters;
    object_words(closure)[BODY] = body;
    object_words(closure)[ENVIRONMENT] = environment;
    object_words(closure)[CAPTURING] = (value)capturing;
    return closure;
}

/* `def` and `set!`. */
static void assign(struct step *step, value operands, int must_be_defined)
{
    value name;
    value x;

    check_parts(operands, 2, 2);
    name = pair_first(operands);
    check_name(name);
    x = eval(second(operands), step->environment, step->capturing);
    if (must_be_defined && symbol_global(name) == UNBOUND) {
        fail(ERROR_UNBOUND_VARIABLE);
    }
    symbol_set_global(name, x);
    finish(step, NIL);
}

static void enter_if(struct step *step, value operands)
{
    value branches;

    check_parts(operands, 2, 3);
    branches = pair_rest(operands);
    if (eval(pair_first(operands), step->environment, step->capturing) != NIL) {
        step->x = pair_first(branches);
    } else {
        branches = pair_rest(branches);
        step->x = branches != NIL ? pair_first(branches) : NIL;
    }
}

static void enter_let(struct step *step, value operands)
{
    value bindings;
    value extended = step->environment;

    check_pair(operands);
    bindings = pair_first(operands);
    check_list(bindings);
    for (; bindings != NIL; bindings = pair_rest(bindings)) {
        value binding = pair_first(bindings);
        value x;

        check_parts(binding, 2, 2);
        check_name(pair_first(binding));
        /* In the environment around the `let`, not the one being built. */
        x = eval(second(binding), step->environment, step->capturing);
        extended = bind(extended, pair_first(binding), x, step->capturing);
    }
    step->environment = extended;
    enter_body(step, pair_rest(operands));
}

static void enter_cond(struct step *step, value clauses)
{
    for (; clauses != NIL; clauses = pair_rest(clauses)) {
        value clause = pair_first(clauses);

        check_pair(clause);
        if (eval(pair_first(clause), step->environment, step->capturing) != NIL) {
            enter_body(step, pair_rest(clause));
            return;
        }
    }
    finish(step, NIL);
}

/* `and` stops at the first false operand, `or` at the first true one. */
static void enter_and_or(struct step *step, value operands, int is_and)
{
    if (operands == NIL) {
        finish(step, is_and ? truth : NIL);
        return;
    }
    for (; pair_rest(operands) != NIL; operands = pair_rest(operands)) {
        value x = eval(pair_first(operands), step->environment, step->capturing);

        if ((x == NIL) == is_and) {
            finish(step, x);
            return;
        }
    }
    step->x = pair_first(operands);
}

static void apply_primitive(struct step *step, value function, size_t base)
{
    const struct primitive *primitive = &primitives[object_words(function)[PRIMITIVE_INDEX]];
    value result;

    if (argument_count - base != primitive->arity) {
        fail(ERROR_ARGUMENT_COUNT);
    }
    result = primitive->function(&arguments[base]);
    argument_count = base;
    finish(step, result);
}

static void apply_closure(struct step *step, value closure, size_t base)
{
    const value *words = object_words(closure);
    value parameters = words[PARAMETERS];
    value environment = words[ENVIRONMENT];
    int capturing = words[CAPTURING] != 0;
    size_t next = base;

    /* The arguments are all evaluated, so what this level bound can go: this is the tail call. */
    frame_top = step->frame_base;
    for (; parameters != NIL; parameters = pair_rest(parameters)) {
        if (next == argument_count) {
            fail(ERROR_ARGUMENT_COUNT);
        }
        environment = bind(environment, pair_first(parameters), arguments[next++], capturing);
    }
    if (next != argument_count) {
        fail(ERROR_ARGUMENT_COUNT);
    }
    argument_count = base;
    step->environment = environment;
    step->capturing = capturing;
    enter_body(step, words[BODY]);
}

static void enter_call(struct step *step)
{
    value function = eval(pair_first(step->x), step->environment, step->capturing);
    value operands;
    size_t base = argument_count;

    for (operands = pair_rest(step->x); operands != NIL; operands = pair_rest(operands)) {
        value x = eval(pair_first(operands), step->environment, step->capturing);

        if (argument_count == MAX_ARGUMENTS) {
            fail(ERROR_STACK_OVERFLOW);
        }
        arguments[argument_count++] = x;
    }
    if (!has_type(function, TYPE_FUNCTION)) {
        fail(ERROR_NOT_A_FUNCTION);
    }
    if (object_words(function)[KIND] == PRIMITIVE) {
        apply_primitive(step, function, base);
    } else {
        apply_closure(step, function, base);
    }
}

static enum form form_of(value head)
{
    int i = 0;

    while (i < CALL && specials[i] != head) {
        i++;
    }
    return (enum form)i;
}

/* One turn of the loop, for a list. */
static void enter_list(struct step *step)
{
    value operands = pair_rest(step->x);

    switch (form_of(pair_first(step->x))) {
    case QUOTE:
        check_parts(operands, 1, 1);
        finish(step, pair_first(operands));
        break;
    case IF:
        enter_if(step, operands);
        break;
    case FN:
        finish(step, make_closure(operands, step->environment));
        break;
    case DEF:
        assign(step, operands, 0);
        break;
    case SET:
        assign(step, operands, 1);
        break;
    case DO:
        enter_body(step, operands);
        break;
    case LET:
        enter_let(step, operands);
        break;
    case COND:
        enter_cond(step, operands);
        break;
    case AND:
        enter_and_or(step, operands, 1);
        break;
    case OR:
        enter_and_or(step, operands, 0);
        break;
    case CALL:
        enter_call(step);
        break;
    }
}

static value eval(value x, value environment, int capturing)
{
    struct step step;

    if (!is_pair(x)) {
        return evaluate_atom(x, environment);
    }
    if (depth == EVAL_MAX_DEPTH) {
        fail(ERROR_STACK_OVERFLOW);
    }
    depth++;
    step.x = x;
    step.environment = environment;
    step.capturing = capturing;
    step.frame_base = frame_top;
    step.done = 0;
    while (!step.done) {
        if (is_pair(step.x)) {
            enter_list(&step);
        } else {
            finish(&step, evaluate_atom(step.x, step.environment));
        }
    }
    frame_top = step.frame_base;
    depth--;
    return step.x;
}

static value symbol_of(const char *name)
{
    return intern((const unsigned char *)name, strlen(name));
}

void eval_init(void)
{
    int i;

    for (i = 0; i < CALL; i++) {
        specials[i] = symbol_of(special_names[i]);
    }
    truth = symbol_of("t");
    symbol_set_global(truth, truth);
}

void define_primitive(const char *name, unsigned arity, primitive_function *function)
{
    value primitive = make_object(TYPE_FUNCTION, 0, PRIMITIVE_WORDS);

    /* The primitives are a fixed set, which the table is sized for. */
    primitives[primitive_count].arity = arity;
    primitives[primitive_count].function = function;
    object_words(primitive)[KIND] = PRIMITIVE;
    object_words(primitive)[PRIMITIVE_INDEX] = primitive_count++;
    symbol_set_global(symbol_of(name), primitive);
}

value evaluate(value form)
{
    /* What is bound at top level is on the heap: a `fn` in the form may capture it. */
    return eval(form, NIL, 1);
}
