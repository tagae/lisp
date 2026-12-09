Hello, world
============

A call is written in parentheses, with the function first and its arguments after it. Where other
languages write `print("hi")`, Lisp writes `(print "hi")`.

There is no `main` function: a program runs what is in its file, from top to bottom. `print` writes
a string exactly as it is, so a line ends only where you put a `\n`.

```lisp
; A comment starts with a semicolon.

(print "Hello, world!\n")
(print "Welcome to the tour.\n")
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


[Contents](README.md) | Next: [Functions](02-functions.md)
