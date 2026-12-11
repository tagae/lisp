Recursion
=========

Lisp-0 has no `for` or `while`. To repeat something, a function calls itself.

`(if test then else)` chooses what to do. The test `(< 0 n)` asks whether 0 is less than `n`. The
only false value is `nil`, and you can leave out the `else` part, which is then `nil`. To do several
things when the test holds, use `cond`, as `count-down` does: it runs the body of the first clause
`(test body ...)` whose test is not `nil`.

Variables never change. What a loop would update, such as a running total, is passed to the next
call as an argument.

```lisp
(def print-number
  (fn (n)
    (print (integer->string n))
    (print "\n")))

; Prints the numbers from `n` down to 1.
(def count-down
  (fn (n)
    (cond ((< 0 n)
           (print-number n)
           (count-down (- n 1))))))

; Adds the numbers from 1 to `n` to `total`.
(def sum-to
  (fn (n total)
    (if (< 0 n)
        (sum-to (- n 1) (+ total n))
        total)))

(count-down 3)
(print-number (sum-to 1000000 0))
```

```console
$ ./run 03-recursion.lisp
3
2
1
500000500000
```

`sum-to` calls itself a million times without running out of stack, because the call is the last
thing it does. Such a _tail call_ takes the place of the call that makes it.


Try it
------

Add this to [`03-recursion.lisp`](03-recursion.lisp). It adds _after_ the recursive call returns, so
every call has to wait for the next one, and the program stops with `error: stack overflow`.

```lisp
(def deep-sum
  (fn (n)
    (if (< 0 n)
        (+ n (deep-sum (- n 1)))
        0)))

(print-number (deep-sum 1000000))
```


Exercise: Powers
----------------

Write `power`, which multiplies `base` by itself `exponent` times:

```lisp
(print-number (power 2 10))   ; 1024
(print-number (power 3 0))    ; 1
```

Then make your recursive call a tail call, with a second function that takes the result so far, as
`sum-to` takes `total`.


Previous: [Functions](02-functions.md) | [Contents](README.md)
