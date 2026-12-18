Special forms
=============

Lisp-0 has eight special forms, hardcoded on both sides: `quote`, `if`, `fn`, `def`, `let`, `cond`,
`and` and `or`. Their shapes, where `...` is any number of expressions and `else` is optional:

```text
(quote datum)    'datum
(if test then else)
(fn [name ...] body ...)
(fn name body ...)
(def name value)
(let [name value ...] body ...)
(cond (test body ...) ...)
(and expression ...)
(or expression ...)
```

A body, that of a `fn`, a `let` or a `cond` clause, is one or more expressions, which run in order:
its value is that of the last, and a body is the one way to sequence.

Brackets hold the parameters of a `fn` and the bindings of a `let`, and have no meaning anywhere
else: they are left for the vectors of the later languages.

A form of another shape is malformed. The interpreter only checks what it needs to take a form
apart: a part missing, one too many, or something else where a name or a list belongs. The compiler
checks the rest as well.


quote
-----

`quote` gives its datum without evaluating it, and `'datum` is short for it. `t` is a symbol whose
value is itself, and `()` is `nil`, which is not a symbol. An integer or a string is its own value.

```lisp
(quote (a b))   ; => (a b)
'a              ; => a
t               ; => t
'()             ; => nil
(symbol? nil)   ; => nil
5               ; => 5
"s"             ; => "s"
'(a (b 1) "c")  ; => (a (b 1) "c")

(quote)         ; error: malformed special form
(quote a b)     ; error: malformed special form
'[a b]          ; error: malformed special form (compiler only)
'(a (b [c]))    ; error: malformed special form (compiler only)
```

Each literal is one object: evaluating it again gives the same object, and no other literal gives
it, even an equal one.

```lisp
(def literal (fn [] "literal"))
(identical? (literal) (literal))    ; => t
(identical? "literal" "literal")    ; => nil

(def quoted (fn [] '(1)))
(identical? (quoted) (quoted))      ; => t
(identical? '(1) '(1))              ; => nil
(identical? "" "")                  ; => nil
()                                  ; => nil
```


if
--

`if` evaluates its test, then one branch: `then` unless the test is `nil`, `else` if it is. Without
an `else`, it is `nil`. Every value but `nil` is true, `0` and `""` included. A branch that does not
run is not evaluated.

```lisp
(if 0 1 2)      ; => 1
(if nil 1 2)    ; => 2
(if nil 1)      ; => nil
(if "" 1 2)     ; => 1
(if t 1)        ; => 1
(if t 1 (undefined))    ; => 1

(if)            ; error: malformed special form
(if t)          ; error: malformed special form
(if t 1 2 3)    ; error: malformed special form
```

A branch that does not run is checked all the same, by the compiler:

```lisp
(if nil (quote))    ; error: malformed special form (compiler only)
```


fn
--

`fn` makes a function, which captures the variables of the forms around it.

```lisp
((fn [] 1 2))           ; => 2
((fn [a b] b a) 1 2)    ; => 1
((fn all 1 all) 2 3)    ; => (2 3)
((fn [] (print kernel "1") (print kernel "2")))     ; writes "12"

(def adder (fn [a] (fn [b] (+ a b))))
((adder 1) 2)   ; => 3

(def make (fn [a] (fn [b] (list a b))))
(def one (make 1))
(def two (make 2))
(list (one 3) (two 4))  ; => ((1 3) (2 4))

(def capture (fn [] (let [a 'kept] (fn [] a))))
(def captured (capture))
(capture)
(captured)              ; => kept

(def from-let (let [a 'top] (fn [] a)))
(from-let)              ; => top
```

A name in place of the parameters takes all the arguments, as a list.

```lisp
(def all (fn arguments arguments))
(all)               ; => nil
(all 1 'b "c")      ; => (1 b "c")

(def keep (fn arguments (fn [] arguments)))
((keep 1 2))        ; => (1 2)
```

A parameter is a name, and no name is repeated. The parameters are between brackets, not
parentheses, and even none at all.

```lisp
(fn)            ; error: malformed special form
(fn [])         ; error: malformed special form
(fn 1 1)        ; error: malformed special form
(fn "a" 1)      ; error: malformed special form
(fn [1] 1)      ; error: malformed special form
(fn [a a] 1)    ; error: malformed special form (compiler only)
(fn (a) 1)      ; error: malformed special form (compiler only)
(fn () 1)       ; error: malformed special form (compiler only)
```


def
---

`def` gives a global its value, for good, and is `nil`. It appears only at top level. A function can
refer to a global that is defined later.

```lisp
(def x 'global)
x                   ; => global

(def uses-later (fn [] later))
(def later 3)
(uses-later)        ; => 3

(def)               ; error: malformed special form
(def x)             ; error: malformed special form
(def x 1 2)         ; error: malformed special form
(def 1 2)           ; error: malformed special form

(let [] (def x 1))              ; error: malformed special form (compiler only)
(def f (fn [] (def x 1)))       ; error: malformed special form (compiler only)
```


let
---

`let` evaluates its body with each name bound to the value after it. With one binding,
`(let [name value] body ...)` is `((fn [name] body ...) value)`, and with more, each is a `let`
around the rest. The values are therefore evaluated in order, each sees the bindings before it, and
a name can come again, which hides the one before.

```lisp
(let [a 1] a 2)             ; => 2
(let [] 1 2)                ; => 2
(let [a 1 b (+ a 1)] b)     ; => 2
(let [y x x 1] y)           ; => global
(let [a 1 a (+ a 1)] a)     ; => 2

(let [a 1 f (fn [] a) a 2] (pair (f) (list a)))
; => (1 2)

(let [a 1] (let [a 2] a) a)                             ; => 1
((fn [y] (let [y 'inner z y] (list y z))) 'outer)       ; => (inner inner)
(let [pair first] (pair '(9)))                          ; => 9
(let [x 'local] x)                                      ; => local
(let [a (print kernel "1") b (print kernel "2")] (print kernel "3"))    ; writes "123"

(def id (fn [x] x))
(let [a (id 'x) b (let [c 'c] (id c)) d (id 'x)] (list a b d))      ; => (x c x)

(let)                       ; error: malformed special form
(let [])                    ; error: malformed special form
(let a 1)                   ; error: malformed special form
(let [a] 1)                 ; error: malformed special form
(let [a 1 b] 1)             ; error: malformed special form
(let [1 2] 1)               ; error: malformed special form
(let ((a 1)) 1)             ; error: malformed special form
(let (a 1) 1)               ; error: malformed special form (compiler only)
(let () 1)                  ; error: malformed special form (compiler only)
```


cond
----

`cond` runs the body of the first clause whose test is not `nil`. With no clause that matches, it is
`nil`. A last clause whose test is `t` catches what the others do not.

```lisp
(cond (nil 1) (t 2))        ; => 2
(cond (nil 1 2) (t 3 4))    ; => 4
(cond (nil 1))              ; => nil
(cond)                      ; => nil
(cond (nil 1) (t 2) (t 3))  ; => 2
(cond (nil (undefined)) (7 3))      ; => 3
(cond ((print kernel "1") nil) (t (print kernel "2") (print kernel "3")))   ; writes "123"

(cond a)                    ; error: malformed special form
(cond ())                   ; error: malformed special form
(cond (t))                  ; error: malformed special form
```


and, or
-------

`and` gives its first operand that is `nil` or else its last, and `(and)` is `t`. `or` gives its
first operand that is not `nil` or else `nil`. Neither evaluates the operands after the one it
gives.

```lisp
(and 1 2)               ; => 2
(and)                   ; => t
(and nil (first 1))     ; => nil
(or nil 2)              ; => 2
(or)                    ; => nil
(or 1 (first 1))        ; => 1
(and 1)                 ; => 1
(or nil)                ; => nil
(and (print kernel "1") (print kernel "2"))     ; writes "1"
(or (print kernel "1") (print kernel "2"))      ; writes "12"
```


Calls
-----

A call evaluates its operator, then its operands from left to right, then checks that the operator
is a function and the number of arguments. (`kernel` is what a program writes with: see
[Programs](programs.md).)

```lisp
(let [] (print kernel "1") ((let [] (print kernel "2") (fn [a b] nil)) (print kernel "3") nil))
; writes "123"

((print kernel "1") (print kernel "2"))
; writes "12"
; error: not a function

(pair (print kernel "1"))
; writes "1"
; error: wrong number of arguments

(x (print kernel "1"))      ; error: unbound variable

(pair (id 1) (pair (id 2) (pair (id 3) nil)))   ; => (1 2 3)
```

Brackets do not make a call, nor any other expression:

```lisp
[pair 1 2]      ; error: malformed special form (compiler only)
```

Calls in tail position do not grow the stack, so a loop can run for as long as it takes. The tail
positions are the last expression of a body, both branches of `if`, and the last operand of `and`
and `or`.

```lisp
(def sum (fn [n total] (if (< 0 n) (sum (- n 1) (+ total n)) total)))
(sum 1000000 0)                 ; => 500000500000

(def even (fn [n] (cond ((identical? n 0) t) (t (odd (- n 1))))))
(def odd (fn [n] (and (< 0 n) (even (- n 1)))))
(even 100000)                   ; => t

(def ping
  (fn arguments
    (if (< 0 (first arguments)) (pong (- (first arguments) 1)) arguments)))
(def pong (fn [n] (ping n 'a 'b)))
(ping 1000000)                  ; => (0 a b)

(def countdown (fn [n] (let [m n] (or (identical? m 0) (countdown (- m 1))))))
(countdown 1000000)             ; => t

(def descend (fn [n] (if (identical? n 0) 'done (descend (- n 1)))))
(descend 100000)                ; => done

; Each function that the loop makes keeps the `n` of its own turn.
(def collect (fn [n all] (if (< 0 n) (collect (- n 1) (pair (fn [] n) all)) all)))
(map (fn [f] (f)) (collect 3 nil))      ; => (1 2 3)
```

Other calls take stack, as much as recursion a few thousand calls deep needs.

```lisp
(def range (fn [n] (if (< 0 n) (pair n (range (- n 1))) nil)))
(def deep-length (fn [list] (if list (+ 1 (deep-length (rest list))) 0)))
(deep-length (range 3000))      ; => 3000
```
