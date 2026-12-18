Errors
======

Both sides check the type of every operand, every index, every argument count, division by zero and
shift counts. Lisp-0 has a fixed table of errors, each with one message and one exit status. On an
error, both sides write the line `error: <message>` to stderr and exit with that status: no values,
no locations. A failing program therefore behaves identically on both sides. Errors with more detail
belong to the later languages.

An example here that does not use `kernel` is a whole program: it has a `main` only if it defines
one.


Program errors
--------------

Program errors are wrong in the source itself:

| Status | Message                  | When                                              |
|--------|--------------------------|---------------------------------------------------|
| 10     | `non-ASCII byte`         | a byte above 127, in the source or an argument    |
| 11     | `bad character`          | a disallowed control character or punctuation     |
| 12     | `bad escape`             | an escape other than `\n`, `\\` and `\"`          |
| 13     | `unterminated string`    | the file ends inside a string                     |
| 14     | `bad integer`            | a word that starts like an integer but is not one |
| 15     | `integer out of range`   | a literal that does not fit a fixnum              |
| 16     | `unbalanced form`        | an unclosed list, a stray `)` or `]`, a lone `'`  |
| 17     | `malformed special form` | wrong shape, inner `def`, misplaced brackets      |
| 18     | `reserved name`          | a reserved name used as a variable                |
| 19     | `already defined`        | `def` of a defined name                           |

The compiler rejects all of them before anything runs. The interpreter checks only what it cannot
read on or take a form apart without: a string or a list that the file ends in (13 and 16), a stray
`)` or `]` or a lone `'` (16), and a special form with a part missing, one too many, or something
else where a name or a list belongs (17). The rest need code of their own, and the interpreter
leaves them out: a byte, an escape or an integer that Lisp-0 does not allow (10 to 12, 14 and 15),
the rest of 17, and 18 and 19. Under the interpreter a program that makes one of them is undefined.
The bootstrap never runs one, because stage 1 compiles everything that the interpreter runs, and the
compiler rejects it there.

Malformed special forms are shown with [the forms](forms.md). The first error in a source is the one
reported.


### Unbalanced forms and unterminated strings

```lisp
)                   ; error: unbalanced form
a)                  ; error: unbalanced form
(                   ; error: unbalanced form
(a (b)              ; error: unbalanced form
'                   ; error: unbalanced form
(')                 ; error: unbalanced form
a '                 ; error: unbalanced form
) [                 ; error: unbalanced form
( [                 ; error: unbalanced form
]                   ; error: unbalanced form
[a                  ; error: unbalanced form
(a]                 ; error: unbalanced form
[a)                 ; error: unbalanced form
(fn [a) a)          ; error: unbalanced form
[']                 ; error: unbalanced form
) "                 ; error: unbalanced form

(a "b)              ; error: unterminated string
( "                 ; error: unterminated string
"                   ; error: unterminated string
"abc\"              ; error: unterminated string (compiler only)
```


### Characters, escapes and integers

```lisp
'#                  ; error: bad character (compiler only)
a#b                 ; error: bad character (compiler only)
{                   ; error: bad character (compiler only)
`a                  ; error: bad character (compiler only)
,a                  ; error: bad character (compiler only)
a_b                 ; error: bad character (compiler only)
\                   ; error: bad character (compiler only)

"\t"                ; error: bad escape (compiler only)
"\x"                ; error: bad escape (compiler only)
"\0"                ; error: bad escape (compiler only)
"\ "                ; error: bad escape (compiler only)

(1+ 2)                              ; error: bad integer (compiler only)
1.5                                 ; error: bad integer (compiler only)
0x                                  ; error: bad integer (compiler only)
99999999999999999999z               ; error: bad integer (compiler only)
12abc                               ; error: bad integer (compiler only)
-5x                                 ; error: bad integer (compiler only)
+0x                                 ; error: bad integer (compiler only)
0xg                                 ; error: bad integer (compiler only)
0X1F                                ; error: bad integer (compiler only)
0x1-                                ; error: bad integer (compiler only)
99999999999999999999x               ; error: bad integer (compiler only)
a 1+ b                              ; error: bad integer (compiler only)

1152921504606846976                 ; error: integer out of range (compiler only)
-1152921504606846977                ; error: integer out of range (compiler only)
0x1000000000000000                  ; error: integer out of range (compiler only)
-0x1000000000000001                 ; error: integer out of range (compiler only)
18446744073709551616                ; error: integer out of range (compiler only)
0x10000000000000000                 ; error: integer out of range (compiler only)
99999999999999999999999999999999    ; error: integer out of range (compiler only)
```


### Reserved and defined names

```lisp
(def if 1)          ; error: reserved name (compiler only)
(def t 1)           ; error: reserved name (compiler only)
(def nil 1)         ; error: reserved name (compiler only)
(fn [nil] 1)        ; error: reserved name (compiler only)
(fn if 1)           ; error: reserved name (compiler only)
(fn t 1)            ; error: reserved name (compiler only)
(let [t 1] t)       ; error: reserved name (compiler only)
(set! t 1)          ; error: reserved name (compiler only)
(def set! 1)        ; error: reserved name (compiler only)
(fn [set!] 1)       ; error: reserved name (compiler only)
(pair if 1)         ; error: reserved name (compiler only)

(def x 1) (def x 2)         ; error: already defined (compiler only)
(def pair 1)                ; error: already defined (compiler only)
(def + 1)                   ; error: already defined (compiler only)
(def write 1)               ; error: already defined (compiler only)
(def symbol 1)              ; error: already defined (compiler only)
(def syscall 1)             ; error: already defined (compiler only)
(def runtime-read-call 1)   ; error: already defined (compiler only)
(def print 1)               ; error: already defined (compiler only)
```


Run-time errors
---------------

| Status | Message                     | When                                    |
|--------|-----------------------------|-----------------------------------------|
| 30     | `unbound variable`          | reading an undefined global             |
| 31     | `not a function`            | calling anything else                   |
| 32     | `wrong number of arguments` | an arity mismatch                       |
| 33     | `wrong type`                | an operand of the wrong type            |
| 34     | `index out of range`        | an index outside a string or bytevector |
| 35     | `value out of range`        | a number that a primitive cannot accept |
| 36     | `division by zero`          | `quotient` by zero                      |
| 37     | `stack overflow`            | recursion too deep                      |
| 38     | `out of memory`             | the heap is exhausted                   |
| 39     | `cannot read file`          | `read-file` fails                       |
| 40     | `cannot write file`         | `write-file` fails                      |
| 41     | `write failed`              | `write` fails                           |

A primitive checks its operands from left to right, the type of each before its range. A form that
could fail in two ways therefore fails the same way on both sides.


### Variables and calls

```lisp
x                           ; error: unbound variable
(f)                         ; error: unbound variable
(def f (fn [] x)) (f)       ; error: unbound variable
(x (print "no"))            ; error: unbound variable
(def x 1)                   ; error: unbound variable

(1)                                 ; error: not a function
("f")                               ; error: not a function
('pair 1 2)                         ; error: not a function
(nil)                               ; error: not a function
(def f (fn [] (1))) (f)             ; error: not a function
(def main 1)                        ; error: not a function

(pair 1)                                    ; error: wrong number of arguments
(pair 1 2 3)                                ; error: wrong number of arguments
((fn [] 1) 2)                               ; error: wrong number of arguments
((fn [a] a))                                ; error: wrong number of arguments
((fn [a b] a) 1)                            ; error: wrong number of arguments
(def f (fn [a] ((fn [b c] b) a))) (f 1)     ; error: wrong number of arguments
(+ 1)                                       ; error: wrong number of arguments
(exit 1)                                    ; error: wrong number of arguments
(def main (fn [] 1))                        ; error: wrong number of arguments
(syscall kernel 1)                          ; error: wrong number of arguments (compiler only)
```


### Operands of the wrong type

```lisp
(first 1)                   ; error: wrong type
(rest "a")                  ; error: wrong type
(+ 'a 1)                    ; error: wrong type
(+ 1 nil)                   ; error: wrong type
(- t 1)                     ; error: wrong type
(* 1 "")                    ; error: wrong type
(quotient 'a 0)             ; error: wrong type
(quotient 1 'a)             ; error: wrong type
(< 1 'b)                    ; error: wrong type
(bit-and 1 nil)             ; error: wrong type
(bit-or nil 1)              ; error: wrong type
(shift-left nil 1)          ; error: wrong type
(shift-left 1 nil)          ; error: wrong type
(shift-right 'a 99)         ; error: wrong type

(string-length 'a)          ; error: wrong type
(string-byte (bytes nil) 0) ; error: wrong type
(string-byte "a" nil)       ; error: wrong type
(bytes->string "a")         ; error: wrong type
(bytes 1)                   ; error: wrong type
(bytes '(nil))              ; error: wrong type
(bytes '(1 "a"))            ; error: wrong type
(bytes (pair 1 2))          ; error: wrong type
(bytes '(a 256))            ; error: wrong type
(bytes-length "a")          ; error: wrong type
(bytes-get "a" 0)           ; error: wrong type
(bytes-get (bytes nil) nil) ; error: wrong type

(symbol 'a)                 ; error: wrong type
(symbol-name "a")           ; error: wrong type
(symbol-name nil)           ; error: wrong type

(read-file "x" "x")                 ; error: wrong type
(read-file kernel (bytes nil))      ; error: wrong type
(write-file nil 1 "a")              ; error: wrong type
(write-file kernel 1 "a")           ; error: wrong type
(write-file kernel "x" "y")         ; error: wrong type
(write 1 1 (bytes nil))             ; error: wrong type
(write nil 9 nil)                   ; error: wrong type
(write kernel nil (bytes nil))      ; error: wrong type
(write kernel 1 "a")                ; error: wrong type
(exit nil 256)                      ; error: wrong type
(exit kernel nil)                   ; error: wrong type
```

The compile-only primitives take the kernel first too:

```lisp
(syscall 1 1 1 0 0 0 0 0)           ; error: wrong type (compiler only)
(syscall kernel 1 nil 0 0 0 0 0)    ; error: wrong type (compiler only)
(load-word 1 8)                     ; error: wrong type (compiler only)
(load-word kernel nil)              ; error: wrong type (compiler only)
(load-byte nil 8)                   ; error: wrong type (compiler only)
(load-byte kernel "a")              ; error: wrong type (compiler only)
(argument-count 1)                  ; error: wrong type (compiler only)
(argument-vector nil)               ; error: wrong type (compiler only)
(make-symbol 'a)                    ; error: wrong type (compiler only)
```


### Numbers and indices

```lisp
(string-byte "a" 1)             ; error: index out of range
(string-byte "a" -1)            ; error: index out of range
(string-byte "" 0)              ; error: index out of range
(bytes-get (bytes nil) 0)       ; error: index out of range
(bytes-get (bytes '(1)) 1)      ; error: index out of range
(bytes-get (bytes '(1)) -1)     ; error: index out of range

(bytes '(1 256))                ; error: value out of range
(bytes '(-1))                   ; error: value out of range
(bytes '(256 a))                ; error: value out of range
(bytes->string (bytes '(0 128))) ; error: value out of range
(write kernel 0 (bytes nil))    ; error: value out of range
(write kernel 3 (bytes nil))    ; error: value out of range
(write kernel -1 (bytes nil))   ; error: value out of range
(write kernel 3 nil)            ; error: value out of range
(exit kernel 256)               ; error: value out of range
(exit kernel -1)                ; error: value out of range
(shift-left 1 64)               ; error: value out of range
(shift-right 1 -1)              ; error: value out of range

(quotient 1 0)                  ; error: division by zero
```


### Resources

Stack overflow and out of memory are errors of the table, but also resource limits: where they
happen is not defined and differs between the two sides. Unbounded recursion and allocation fail.

```lisp
(def f (fn [] (pair 1 (f)))) (f)                ; error: stack overflow
(def f (fn [] (f) 1)) (f)                       ; error: stack overflow
(def f (fn [a b c] (f a b (f a b c)))) (f 1 2 3) ; error: stack overflow
(def f (fn [] (let [a (f)] a))) (f)             ; error: stack overflow

(def times (fn [b n l] (if (< 0 n) (times b (- n 1) (pair b l)) (bytes l))))
(times (times 0 1000000 nil) 1000000 nil)
; error: out of memory
```


### Files

```lisp
(read-file kernel "/nonexistent/file")              ; error: cannot read file
(read-file kernel "")                               ; error: cannot read file
(read-file kernel ".")                              ; error: cannot read file
(read-file kernel (bytes->string (bytes '(46 0 0)))) ; error: cannot read file

(write-file kernel "/nonexistent/file" (bytes nil)) ; error: cannot write file
(write-file kernel "." (bytes nil))                 ; error: cannot write file
```
