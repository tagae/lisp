The prelude
===========

The prelude is the Lisp-0 library that the compiler is written with, and every program that it
compiles has it (see `compiler/prelude.lisp`). The examples also use `reduce`, `remainder`,
`string-append` and `integer->string`, which are for the checks alone (see `check/support.lisp`).

A function of the prelude recurses only in tail position, so a list or a string can be far longer
than the stack is deep.


Predicates and order
--------------------

```lisp
(not nil)           ; => t
(not 0)             ; => nil
(> 2 1)             ; => t
(> 1 2)             ; => nil
(> 1 1)             ; => nil
(<= 1 2)            ; => t
(<= 1 1)            ; => t
(<= 2 1)            ; => nil
(>= 2 1)            ; => t
(>= 1 1)            ; => t
(>= 1 2)            ; => nil
```


Lists
-----

`list` gives its arguments as a list. `nth` counts from 0, and is `nil` past the end. `entry-of`
gives the first of a list of lists that starts with a value. `map` applies its function from the
first element on.

```lisp
(list 'a 'b 'c)                                 ; => (a b c)
(list)                                          ; => nil
(first (second (map list '(a b))))              ; => b
(second '(a b c))                               ; => b
(nth '(a b c) 0)                                ; => a
(nth '(a b c) 2)                                ; => c
(nth '(a b c) 3)                                ; => nil
(second (entry-of 'b '((a 1) (b 2) (b 3))))     ; => 2
(entry-of 'c '((a 1) (b 2)))                    ; => nil
(length '(a b c))                               ; => 3
(length nil)                                    ; => 0
(reverse '(a b c))                              ; => (c b a)
(reverse nil)                                   ; => nil
(append '(a b) '(c d))                          ; => (a b c d)
(append nil '(c))                               ; => (c)
(append '(a) nil)                               ; => (a)
(map (fn [n] (* n n)) '(1 2 3))                 ; => (1 4 9)
(map not nil)                                   ; => nil
(map (fn [string] (print kernel string)) '("a" "b" "c\n"))  ; writes "abc\n"
(reduce - 10 '(1 2 3))                          ; => 4
(reduce - 10 nil)                               ; => 10
(member? 'b '(a b c))                           ; => t
(member? 'c '(a b c))                           ; => t
(member? 'd '(a b c))                           ; => nil
(member? 'a nil)                                ; => nil
```

Lists far longer than the stack is deep:

```lisp
(def count-down (fn [n list] (if (< 0 n) (count-down (- n 1) (pair n list)) list)))
(def long (count-down 100000 nil))

(length long)                   ; => 100000
(first (reverse long))          ; => 100000
(length (append long long))     ; => 200000
(length (map not long))         ; => 100000
(reduce + 0 long)               ; => 5000050000
(member? 100000 long)           ; => t
```


Strings and bytevectors
-----------------------

`string=?` compares strings by their contents. A function whose name ends in `-onto` gives its bytes
as a list, followed by those in its last argument. `string-hash` gives a number from 0 to 2^30 - 1
that depends only on the bytes of the string.

```lisp
(string=? "" "")                                ; => t
(string=? "abc" "abc")                          ; => t
(string=? "abc" "abd")                          ; => nil
(string=? "ab" "abc")                           ; => nil
(string=? "a" "")                               ; => nil
(bytes-get (string->bytes "ab") 1)              ; => 98
(bytes-length (string->bytes ""))               ; => 0
(string-append "ab" "cd")                       ; => "abcd"
(string-append "" "")                           ; => ""
(list->string '(97 98))                         ; => "ab"
(list->string nil)                              ; => ""
(list->string (string-onto "abc" 2 '(100)))     ; => "abd"
(range-onto (string->bytes "abcde") 1 3 '(7))   ; => (98 99 7)
(range-onto (string->bytes "ab") 1 1 '(1))      ; => (1)
(big-32-onto 0x1FFFE0102 '(7))                  ; => (255 254 1 2 7)

(identical? (string-hash "abc") (string-hash (string-append "ab" "c")))  ; => t

(let [hash (string-hash "a rather long string, long enough to wrap many times")]
  (and (>= hash 0) (<= hash 0x3FFFFFFF)))
; => t
```

`(zeros count)` is a bytevector of so many zeros.

```lisp
(def all-zero?
  (fn [bytes i]
    (or (identical? i (bytes-length bytes))
        (and (identical? (bytes-get bytes i) 0) (all-zero? bytes (+ i 1))))))
(def zeros-of?
  (fn [count] (and (identical? (bytes-length (zeros count)) count) (all-zero? (zeros count) 0))))

(zeros-of? 0)           ; => t
(zeros-of? 1)           ; => t
(zeros-of? 7)           ; => t
(zeros-of? 4096)        ; => t
```


Numbers
-------

`integer->string` gives a number in decimal.

```lisp
(integer->string 0)                         ; => "0"
(integer->string 7)                         ; => "7"
(integer->string 10)                        ; => "10"
(integer->string -305)                      ; => "-305"
(integer->string 1152921504606846975)       ; => "1152921504606846975"
(integer->string -1152921504606846976)      ; => "-1152921504606846976"
```


Tables
------

A table maps strings to values, by the contents of the string, and `nil` is the empty one.
`table-with` gives a new table, and leaves the one that it was given as it was.

```lisp
(def small (table-with (table-with (table-with nil "a" 1) "b" 2) "" 3))
(def replaced (table-with small "a" 4))

(table-get nil "a")                         ; => nil
(table-get small "c")                       ; => nil
(table-get small "a")                       ; => 1
(table-get small "b")                       ; => 2
(table-get small "")                        ; => 3
(table-get small (string-append "" "a"))    ; => 1
(table-get replaced "a")                    ; => 4
(table-get replaced "b")                    ; => 2
```

A table of many keys, and the same with all of them replaced:

```lisp
(def table-of
  (fn [table i count change]
    (if (< i count)
        (table-of (table-with table (integer->string i) (+ i change)) (+ i 1) count change)
        table)))
(def table-holds?
  (fn [table i count change]
    (or (identical? i count)
        (and (identical? (table-get table (integer->string i)) (+ i change))
             (table-holds? table (+ i 1) count change)))))
(def big (table-of nil 0 5000 0))
(def big-replaced (table-of big 0 5000 1))

(table-holds? big-replaced 0 5000 1)        ; => t
(table-holds? big 0 5000 0)                 ; => t
(table-get big "5000")                      ; => nil
```


SHA-256
-------

`(sha256 bytes start count)` is the digest, a bytevector of 32 bytes, of the `count` bytes from
`start` on. The digests here were made by another implementation.

```lisp
(def hex-digit (fn [n] (string-byte "0123456789abcdef" n)))
(def hex-onto
  (fn [bytes i tail]
    (if (< 0 i)
        (let [byte (bytes-get bytes (- i 1))
              digits (pair (hex-digit (shift-right byte 4))
                           (pair (hex-digit (bit-and byte 15)) tail))]
          (hex-onto bytes (- i 1) digits))
        tail)))
(def digest
  (fn [bytes start count] (list->string (hex-onto (sha256 bytes start count) 32 nil))))
(def digest-of (fn [string] (digest (string->bytes string) 0 (string-length string))))

(digest-of "")
; => "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
(digest-of "abc")
; => "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
(digest-of "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq")
; => "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1"
```

The byte `i` of `counting` is the remainder of `i` by 251, which shows the lengths about the ends of
the padding, and a range that does not start at 0.

```lisp
(def counting-onto
  (fn [count tail]
    (if (< 0 count) (counting-onto (- count 1) (pair (remainder (- count 1) 251) tail)) tail)))
(def counting (bytes (counting-onto 10000 nil)))

(digest counting 0 1)
; => "6e340b9cffb37a989ca544e6bb780a2c78901d3fb33738768511a30617afa01d"
(digest counting 0 55)
; => "463eb28e72f82e0a96c0a4cc53690c571281131f672aa229e0d45ae59b598b59"
(digest counting 0 56)
; => "da2ae4d6b36748f2a318f23e7ab1dfdf45acdc9d049bd80e59de82a60895f562"
(digest counting 0 63)
; => "29af2686fd53374a36b0846694cc342177e428d1647515f078784d69cdb9e488"
(digest counting 0 64)
; => "fdeab9acf3710362bd2658cdc9a29e8f9c757fcf9811603a8c447cd1d9151108"
(digest counting 0 65)
; => "4bfd2c8b6f1eec7a2afeb48b934ee4b2694182027e6d0fc075074f2fabb31781"
(digest counting 0 119)
; => "da18797ed7c3a777f0847f429724a2d8cd5138e6ed2895c3fa1a6d39d18f7ec6"
(digest counting 0 120)
; => "f52b23db1fbb6ded89ef42a23ce0c8922c45f25c50b568a93bf1c075420bbb7c"
(digest counting 7 4096)
; => "d8bcdf0ad07a52a3d4c8796c80c2598709b07f9d3cd85e0d360889188246bbce"
(digest counting 0 10000)
; => "0cd0bf930677960951dda8588edcb6b293c0c3b26ef3ba72cddff4ddfc6822c7"
```


Output
------

`print` writes a string to stdout, and `print-error` to stderr.

```lisp
(print kernel "")           ; writes ""
(print-error kernel "")     ; writes ""
```
