; Checks the prelude (compiler/prelude.lisp) and the helpers of the checks (check/support.lisp),
; which are loaded before this file. A check that fails writes its name, and the program ends with
; `done`.

(def is-string (fn [name x y] (expect name (string=? x y))))

(def same-elements?
  (fn [a b]
    (if (and a b)
        (and (identical? (first a) (first b)) (same-elements? (rest a) (rest b)))
        (identical? a b))))
(def is-list (fn [name x y] (expect name (same-elements? x y))))

; Predicates and order.
(def order-checks
  (list (expect "not" (and (not nil) (identical? (not 0) nil)))
        (expect ">" (and (> 2 1) (not (> 1 2)) (not (> 1 1))))
        (expect "<=" (and (<= 1 2) (<= 1 1) (not (<= 2 1))))
        (expect ">=" (and (>= 2 1) (>= 1 1) (not (>= 1 2))))))

; Lists.
(def list-checks
  (list (is-list "list" (list 'a 'b 'c) '(a b c))
        (is "list-empty" (list) nil)
        (is "list-as-value" (first (second (map list '(a b)))) 'b)
        (is "second" (second '(a b c)) 'b)
        (expect "nth"
                (and (identical? (nth '(a b c) 0) 'a)
                     (identical? (nth '(a b c) 2) 'c)
                     (not (nth '(a b c) 3))))
        (expect "entry-of"
                (and (identical? (second (entry-of 'b '((a 1) (b 2) (b 3)))) 2)
                     (not (entry-of 'c '((a 1) (b 2))))))
        (is "length" (length '(a b c)) 3)
        (is "length-empty" (length nil) 0)
        (is-list "reverse" (reverse '(a b c)) '(c b a))
        (is-list "reverse-empty" (reverse nil) nil)
        (is-list "append" (append '(a b) '(c d)) '(a b c d))
        (is-list "append-empty-front" (append nil '(c)) '(c))
        (is-list "append-empty-back" (append '(a) nil) '(a))
        (is-list "map" (map (fn [n] (* n n)) '(1 2 3)) '(1 4 9))
        (is-list "map-empty" (map not nil) nil)
        (is "reduce" (reduce - 10 '(1 2 3)) 4)
        (is "reduce-empty" (reduce - 10 nil) 10)
        (expect "member?" (and (member? 'b '(a b c)) (member? 'c '(a b c))))
        (expect "member?-not" (and (not (member? 'd '(a b c))) (not (member? 'a nil))))))

; Lists far longer than the stack is deep.
(def count-down (fn [n list] (if (< 0 n) (count-down (- n 1) (pair n list)) list)))
(def long (count-down 100000 nil))
(def long-list-checks
  (list (is "long-length" (length long) 100000)
        (is "long-reverse" (first (reverse long)) 100000)
        (is "long-append" (length (append long long)) 200000)
        (is "long-map" (length (map not long)) 100000)
        (is "long-reduce" (reduce + 0 long) 5000050000)
        (expect "long-member?" (member? 100000 long))))

; Strings and bytevectors.
(def bytes-checks
  (list (expect "string=?" (and (string=? "" "") (string=? "abc" "abc")))
        (expect "string=?-not"
                (and (not (string=? "abc" "abd"))
                     (not (string=? "ab" "abc"))
                     (not (string=? "a" ""))))
        (is "string->bytes" (bytes-get (string->bytes "ab") 1) 98)
        (is "string->bytes-length" (bytes-length (string->bytes "")) 0)
        (is-string "string-append" (string-append "ab" "cd") "abcd")
        (is-string "string-append-empty" (string-append "" "") "")
        (is "string-hash" (string-hash "abc") (string-hash (string-append "ab" "c")))
        (expect "string-hash-range"
                (let [hash (string-hash "a rather long string, long enough to wrap many times")]
                  (and (>= hash 0) (<= hash 0x3FFFFFFF))))
        (is-string "list->string" (list->string '(97 98)) "ab")
        (is-string "list->string-empty" (list->string nil) "")
        (is-string "string-onto" (list->string (string-onto "abc" 2 '(100))) "abd")
        (is-list "range-onto" (range-onto (string->bytes "abcde") 1 3 '(7)) '(98 99 7))
        (is-list "range-onto-empty" (range-onto (string->bytes "ab") 1 1 '(1)) '(1))
        (is-list "big-32-onto" (big-32-onto 0x1FFFE0102 '(7)) '(255 254 1 2 7))))

; Zeros.
(def all-zero?
  (fn [bytes i]
    (or (identical? i (bytes-length bytes))
        (and (identical? (bytes-get bytes i) 0) (all-zero? bytes (+ i 1))))))
(def zeros-of?
  (fn [count] (and (identical? (bytes-length (zeros count)) count) (all-zero? (zeros count) 0))))
(def zeros-checks
  (list (expect "zeros" (and (zeros-of? 0) (zeros-of? 1) (zeros-of? 7) (zeros-of? 4096)))))

; Numbers.
(def number-checks
  (list (is-string "integer->string-0" (integer->string 0) "0")
        (is-string "integer->string-7" (integer->string 7) "7")
        (is-string "integer->string-10" (integer->string 10) "10")
        (is-string "integer->string-negative" (integer->string -305) "-305")
        (is-string "integer->string-largest"
                   (integer->string 1152921504606846975)
                   "1152921504606846975")
        (is-string "integer->string-smallest"
                   (integer->string -1152921504606846976)
                   "-1152921504606846976")))

; Tables.
(def small (table-with (table-with (table-with nil "a" 1) "b" 2) "" 3))
(def replaced (table-with small "a" 4))
(def table-checks
  (list (is "table-empty" (table-get nil "a") nil)
        (is "table-missing" (table-get small "c") nil)
        (is "table-get" (table-get small "a") 1)
        (is "table-get-other" (table-get small "b") 2)
        (is "table-get-empty-key" (table-get small "") 3)
        ; By contents, not by identity.
        (is "table-by-contents" (table-get small (string-append "" "a")) 1)
        (is "table-replace" (table-get replaced "a") 4)
        (is "table-replace-other" (table-get replaced "b") 2)))

; A table of many keys, and the same with all of them replaced.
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
(def many-keys-checks
  (list (expect "table-many-replaced" (table-holds? big-replaced 0 5000 1))
        (expect "table-many-unchanged" (table-holds? big 0 5000 0))
        (is "table-many-missing" (table-get big "5000") nil)))

; SHA-256, against digests made by another implementation.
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

(def sha256-checks
  (list (is-string "sha256-empty"
                   (digest-of "")
                   "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        (is-string "sha256-abc"
                   (digest-of "abc")
                   "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        (is-string "sha256-two-blocks"
                   (digest-of "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq")
                   "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1")))

; The byte i is the remainder of i by 251: lengths about the ends of the padding, and a range that
; does not start at 0.
(def counting-onto
  (fn [count tail]
    (if (< 0 count) (counting-onto (- count 1) (pair (remainder (- count 1) 251) tail)) tail)))
(def counting (bytes (counting-onto 10000 nil)))
(def is-digest
  (fn [start count expected]
    (expect (string-append "sha256-of-" (integer->string count))
            (string=? (digest counting start count) expected))))
(def sha256-range-checks
  (list (is-digest 0 1 "6e340b9cffb37a989ca544e6bb780a2c78901d3fb33738768511a30617afa01d")
        (is-digest 0 55 "463eb28e72f82e0a96c0a4cc53690c571281131f672aa229e0d45ae59b598b59")
        (is-digest 0 56 "da2ae4d6b36748f2a318f23e7ab1dfdf45acdc9d049bd80e59de82a60895f562")
        (is-digest 0 63 "29af2686fd53374a36b0846694cc342177e428d1647515f078784d69cdb9e488")
        (is-digest 0 64 "fdeab9acf3710362bd2658cdc9a29e8f9c757fcf9811603a8c447cd1d9151108")
        (is-digest 0 65 "4bfd2c8b6f1eec7a2afeb48b934ee4b2694182027e6d0fc075074f2fabb31781")
        (is-digest 0 119 "da18797ed7c3a777f0847f429724a2d8cd5138e6ed2895c3fa1a6d39d18f7ec6")
        (is-digest 0 120 "f52b23db1fbb6ded89ef42a23ce0c8922c45f25c50b568a93bf1c075420bbb7c")
        (is-digest 7 4096 "d8bcdf0ad07a52a3d4c8796c80c2598709b07f9d3cd85e0d360889188246bbce")
        (is-digest 0 10000 "0cd0bf930677960951dda8588edcb6b293c0c3b26ef3ba72cddff4ddfc6822c7")))

; Output.
(def main
  (fn [kernel arguments]
    (print kernel "")
    (print-error kernel "")
    ; `map` applies its function from the first element on.
    (map (fn [string] (print kernel string)) '("a" "b" "c\n"))
    (report kernel
            (list order-checks
                  list-checks
                  long-list-checks
                  bytes-checks
                  zeros-checks
                  number-checks
                  table-checks
                  many-keys-checks
                  sha256-checks
                  sha256-range-checks))))
