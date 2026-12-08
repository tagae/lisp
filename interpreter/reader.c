/*
 * The reader (see reader.h).
 *
 * Strict C99, standard library only, no compiler extensions.
 */

#include <string.h>

#include "error.h"
#include "lexer.h"
#include "reader.h"
#include "symbol.h"

static value read_form(struct lexer *lexer, struct token token, int depth);

static enum error error_of(enum lex_error error)
{
    switch (error) {
    case LEX_NON_ASCII:
        return ERROR_NON_ASCII;
    case LEX_BAD_ESCAPE:
        return ERROR_BAD_ESCAPE;
    case LEX_UNTERMINATED_STRING:
        return ERROR_UNTERMINATED_STRING;
    case LEX_BAD_INTEGER:
        return ERROR_BAD_INTEGER;
    case LEX_INTEGER_RANGE:
        return ERROR_INTEGER_RANGE;
    case LEX_OK: /* Not the error of an error token. */
    case LEX_BAD_CHARACTER:
        break;
    }
    return ERROR_BAD_CHARACTER;
}

static struct token next_token(struct lexer *lexer)
{
    struct token token = lexer_next(lexer);

    if (token.kind == TOKEN_ERROR) {
        fail(error_of(token.error));
    }
    return token;
}

/* The depth one level further down. */
static int deeper(int depth)
{
    if (depth == READER_MAX_DEPTH) {
        fail(ERROR_STACK_OVERFLOW);
    }
    return depth + 1;
}

/* The forms up to a token of the kind `last`, as a list. A loop: a long list is not a deep one. */
static value read_forms(struct lexer *lexer, enum token_kind last, int depth)
{
    value head = NIL;
    value tail = NIL;
    struct token token;

    for (token = next_token(lexer); token.kind != last; token = next_token(lexer)) {
        value pair = make_pair(read_form(lexer, token, depth), NIL);

        if (head == NIL) {
            head = pair;
        } else {
            pair_set_rest(tail, pair);
        }
        tail = pair;
    }
    return head;
}

static value read_quoted(struct lexer *lexer, int depth)
{
    value datum = read_form(lexer, next_token(lexer), depth);
    value operands = make_pair(datum, NIL);

    return make_pair(intern((const unsigned char *)"quote", 5), operands);
}

static value read_word(const struct token *token)
{
    if (token->length == 3 && memcmp(token->text, "nil", 3) == 0) {
        return NIL;
    }
    return intern(token->text, token->length);
}

static value read_string(const struct token *token)
{
    value string = make_byte_object(TYPE_STRING, token->decoded_length);

    token_decode_string(token, object_bytes(string));
    return string;
}

/* The form that starts with `token`. */
static value read_form(struct lexer *lexer, struct token token, int depth)
{
    switch (token.kind) {
    case TOKEN_OPEN:
        return read_forms(lexer, TOKEN_CLOSE, deeper(depth));
    case TOKEN_QUOTE:
        return read_quoted(lexer, deeper(depth));
    case TOKEN_SYMBOL:
        return read_word(&token);
    case TOKEN_INTEGER:
        return make_fixnum((uint64_t)token.integer);
    case TOKEN_STRING:
        return read_string(&token);
    case TOKEN_CLOSE:
    case TOKEN_END:
    case TOKEN_ERROR: /* next_token does not return one. */
        break;
    }
    fail(ERROR_UNBALANCED_FORM);
    return NIL;
}

value read_source(const unsigned char *source, size_t length)
{
    struct lexer lexer;

    lexer_init(&lexer, source, length);
    return read_forms(&lexer, TOKEN_END, 0);
}
