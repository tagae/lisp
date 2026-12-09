Functions
=========

`fn` makes a function and `def` gives it a name. So `square` below is a function of one parameter,
`n`. There is no `return`: the value of the body is the result of the call.

Arithmetic is made of calls too: `(* n n)` multiplies and `(+ a b)` adds.

A function body is a single expression. When you want to do several things in order, wrap them in
`do`, as `print-number` does.

```lisp
(def square
  (fn (n) (* n n)))

(def sum-of-squares
  (fn (a b) (+ (square a) (square b))))

; `print` takes a string, so a number is converted first. `do` runs expressions one after another.
(def print-number
  (fn (n)
    (do (print (integer->string n))
        (print "\n"))))

(print-number (square 7))
(print-number (sum-of-squares 3 4))
```

```console
$ ./run 02-functions.lisp
49
25
```


Try it
------

Edit [`02-functions.lisp`](02-functions.lisp) and run it again.

* Define `cube` and print `(cube 3)`.
* Print `(+ 1 (+ 2 3))`. `+` takes exactly two arguments, so adding three numbers takes two calls.
* Call `(square 2 3)`. A function takes exactly as many arguments as it has parameters, so the
  program stops with `error: wrong number of arguments`.


Previous: [Hello, world](01-hello.md) | [Contents](README.md) | Next: [Recursion](03-recursion.md)
