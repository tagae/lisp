Programs
========

A program is its top-level forms, which are evaluated in order, and then the call
`(main kernel arguments)`. `main` is a function that the program defines, and `arguments` is the
list of the strings that its command line gives it. The program ends when `main` returns, whatever
the value.


The kernel
----------

`kernel` is the one value that the system can be reached with. No form and no primitive gives it,
and no name refers to it: a program has it because `main` is called with it, and a function because
a caller passed it on or because it captured it.

What has an effect outside the program takes the kernel first: `read-file`, `write-file`, `write`
and `exit`, and the functions that use them, such as `print`.

```lisp
(print kernel "a")                  ; writes "a"
(write 1 1 (bytes 0))               ; error: wrong type
(write nil 1 (bytes 0))             ; error: wrong type
```

It is a value like any other, of a type of its own.

```lisp
(identical? kernel kernel)          ; => t
(pair? kernel)                      ; => nil
(symbol? kernel)                    ; => nil
(integer? kernel)                   ; => nil
```

To hand out less than the kernel, a function hands out one that captured it, which does only what it
was made for.

```lisp
(def printer (fn [kernel] (fn [string] (print kernel string))))
(let [say (printer kernel)] (say "a") (say "b"))
; writes "ab"
```
