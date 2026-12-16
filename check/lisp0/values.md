Values
======

Lisp-0 has pairs, symbols, fixnums, strings, bytevectors, functions and `nil`, and these are the
primitives that make them and take them apart. No primitive changes a value.

`identical?` is the only equality. An object on the heap is identical to itself alone, so two with
the same contents are two. Symbols are interned, and a fixnum and `nil` are identical to their
equals.


Pairs
-----

`pair` makes a new pair, which `first` and `rest` take apart. `first` and `rest` of `nil` are `nil`.

```lisp
(first (pair 1 2))                  ; => 1
(rest (pair 1 2))                   ; => 2
(first nil)                         ; => nil
(rest nil)                          ; => nil
(pair? (pair nil nil))              ; => t
(pair? nil)                         ; => nil
(identical? (pair 1 2) (pair 1 2))  ; => nil
```


Types
-----

`symbol?` and `integer?` tell symbols and fixnums from the rest. `t` is a symbol, and `nil` is not.

```lisp
(symbol? 'a)        ; => t
(symbol? t)         ; => t
(symbol? nil)       ; => nil
(symbol? "a")       ; => nil

(integer? 0)        ; => t
(integer? -1)       ; => t
(integer? nil)      ; => nil
(integer? "1")      ; => nil
```


Arithmetic
----------

Fixnums are 61-bit signed integers. `+`, `-` and `*` give their sum, difference and product, and
`quotient` truncates toward zero. `<` gives `t` or `nil`. A result that does not fit a fixnum is
undefined, so the examples stop at the extremes.

```lisp
(+ 1 2)             ; => 3
(+ 1 -3)            ; => -2
(- 1 2)             ; => -1
(* 3 4)             ; => 12
(* -3 4)            ; => -12
(* 3 -4)            ; => -12
(* -3 -4)           ; => 12
(* 0 -4)            ; => 0

(quotient 7 2)      ; => 3
(quotient -7 2)     ; => -3
(quotient 7 -2)     ; => -3
(quotient -7 -2)    ; => 3

(< 1 2)             ; => t
(< 2 1)             ; => nil
(< 1 1)             ; => nil
(< -1 0)            ; => t
(< 0 -1)            ; => nil
(< -2 -1)           ; => t
```

The extremes are `-1152921504606846976` and `1152921504606846975`.

```lisp
(def largest 1152921504606846975)
(def smallest -1152921504606846976)

(< smallest largest)            ; => t
(< largest smallest)            ; => nil
(+ largest smallest)            ; => -1
(* smallest 1)                  ; => -1152921504606846976
(* 576460752303423488 -2)       ; => -1152921504606846976
(quotient smallest 2)           ; => -576460752303423488
(quotient smallest smallest)    ; => 1
```


Bits
----

`bit-and` and `bit-or` work on the two's complement of their operands, so a negative number has its
upper bits set. `shift-left` and `shift-right` take a count from 0 to 63, and `shift-right` keeps
the sign: it rounds toward negative infinity.

```lisp
(bit-and 12 10)                 ; => 8
(bit-or 12 10)                  ; => 14
(bit-and -1 5)                  ; => 5
(bit-or -8 7)                   ; => -1

(shift-left 3 4)                ; => 48
(shift-left -3 4)               ; => -48
(shift-left -1 60)              ; => -1152921504606846976
(shift-left 0 63)               ; => 0

(shift-right 7 1)               ; => 3
(shift-right -7 1)              ; => -4
(shift-right largest 63)        ; => 0
(shift-right -1 63)             ; => -1
(shift-right smallest 0)        ; => -1152921504606846976
```


Strings
-------

A string is a sequence of ASCII bytes, indexed from 0. An escape in a literal is one byte.

```lisp
(string-length "abc")       ; => 3
(string-length "")          ; => 0
(string-byte "abc" 1)       ; => 98
(string-byte "\n" 0)        ; => 10
```


Bytevectors
-----------

`(bytes parts)` is a new bytevector of the parts in a list, each a byte, from 0 to 255, or a
bytevector, whose bytes it takes.

```lisp
(def b (bytes '(65 0 255)))
(bytes-length b)                    ; => 3
(bytes-get b 0)                     ; => 65
(bytes-get b 2)                     ; => 255
(bytes-length (bytes nil))          ; => 0
(identical? (bytes (list b)) b)     ; => nil

(let [joined (bytes (list b 1 (bytes nil) b))]
  (list (bytes-length joined) (bytes-get joined 2) (bytes-get joined 3) (bytes-get joined 4)))
; => (7 255 1 65)
```

`(bytes->string b)` is a new string of the bytes of `b`, which are ASCII. A string can hold a zero
byte.

```lisp
(def ascii (bytes '(65 0)))
(string-length (bytes->string (bytes nil)))                 ; => 0
(identical? (bytes->string ascii) (bytes->string ascii))    ; => nil

(let [s (bytes->string ascii)]
  (list (string-length s) (string-byte s 0) (string-byte s 1)))
; => (2 65 0)
```


Symbols
-------

`symbol` gives the symbol with a name, the same one for any string with it, and `symbol-name` gives
the name of a symbol: always the same string, never one that another expression gives. The symbol
named `"nil"` is a symbol, not `nil`.

```lisp
(def abc (bytes '(97 98 99)))
(symbol (bytes->string abc))                        ; => abc

(identical? (symbol-name 'abc) (symbol-name 'abc))  ; => t
(string-length (symbol-name 'abc))                  ; => 3

(let [name (bytes->string (bytes '(97 98)))]
  (identical? (symbol-name (symbol name)) name))    ; => nil

(symbol? (symbol "nil"))                            ; => t
(identical? (symbol "nil") nil)                     ; => nil
```


Primitives as values
--------------------

A primitive is a value like any other: it can be passed and called.

```lisp
(def apply2 (fn [f x y] (f x y)))
(apply2 + 1 2)      ; => 3
```
