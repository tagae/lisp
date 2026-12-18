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


Exit
----

`exit` ends the program at once, with a status from 0 to 255.

```lisp
(print kernel "a")
(exit kernel 7)
(print kernel "b")
; writes "a"
; exits 7

; From inside a call, before the other operands.
(def stop (fn [kernel] (exit kernel 3)))
(pair (stop kernel) (print kernel "b"))     ; exits 3

(exit kernel 0) (exit kernel 1)             ; exits 0
(exit kernel 255)                           ; exits 255
```


Files
-----

`write-file` makes the file at a path hold the bytes of a bytevector, and nothing else, and is
`nil`. `read-file` gives the whole of a file as a bytevector. The examples get the path of a file
that they can write as their first argument.

```lisp
; The numbers from 0 on, by their low byte.
(def counting-onto
  (fn [count tail]
    (if (< 0 count) (counting-onto (- count 1) (pair (remainder (- count 1) 256) tail)) tail)))
(def counting (fn [count] (bytes (counting-onto count nil))))
(def counts?
  (fn [bytes i]
    (or (identical? i (bytes-length bytes))
        (and (identical? (bytes-get bytes i) (remainder i 256))
             (counts? bytes (+ i 1))))))

(def written-back
  (fn [kernel path bytes]
    (write-file kernel path bytes)
    (read-file kernel path)))

; Every byte, and more than is read at once.
(let [large (written-back kernel (first arguments) (counting 200000))]
  (list (bytes-length large) (counts? large 0)))
; => (200000 t)

(let [small (written-back kernel (first arguments) (counting 3))]
  (list (bytes-length small) (counts? small 0)))
; => (3 t)

(bytes-length (written-back kernel (first arguments) (bytes nil)))   ; => 0
(write-file kernel (first arguments) (bytes nil))                    ; => nil
```
