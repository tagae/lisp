Hello, world
============

A call is written in parentheses, with the function first and its arguments after it. Where other
languages write `print(kernel, "hi")`, Lisp writes `(print kernel "hi")`.

A program starts with a call of `main`, which it defines as a function of two parameters.
`arguments` is the list of what its command line gives it. `kernel` is the key to the world outside:
nothing can write, read a file or exit without it, and only `main` is given it. A function that
writes is one that somebody passed the kernel to, as `main` does here for `print`.

`print` writes a string exactly as it is, so a line ends only where you put a `\n`.

```lisp
; A comment starts with a semicolon.

(def main
  (fn [kernel arguments]
    (print kernel "Hello, world!\n")
    (print kernel "Welcome to the tour.\n")))
```

```console
$ ./run 01-hello.lisp
Hello, world!
Welcome to the tour.
```


Try it
------

Edit [`01-hello.lisp`](01-hello.lisp) and run it again.

* Remove the `\n` from the first string.
* Delete the very last parenthesis. The compiler answers `error: unbalanced form`.
* Write `(print 1 "Hello, world!\n")`. The program stops with `error: wrong type`, since a number is
  not the kernel.


[Contents](README.md) | Next: [Functions](02-functions.md)
