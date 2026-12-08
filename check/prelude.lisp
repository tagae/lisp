; Checks the prelude (compiler/prelude.lisp), which is loaded before this file. A check that fails
; writes its name, and the program ends with `done`.

(def expect (fn (name holds) (if holds nil (print (string-append name "\n")))))
(def is (fn (name x y) (expect name (identical? x y))))
(def is-string (fn (name x y) (expect name (string=? x y))))

(def same-elements?
  (fn (a b)
    (if (and a b)
        (and (identical? (first a) (first b)) (same-elements? (rest a) (rest b)))
        (identical? a b))))
(def is-list (fn (name x y) (expect name (same-elements? x y))))

(expect "not" (and (not nil) (identical? (not 0) nil)))
(expect ">" (and (> 2 1) (not (> 1 2)) (not (> 1 1))))
(expect "<=" (and (<= 1 2) (<= 1 1) (not (<= 2 1))))
(expect ">=" (and (>= 2 1) (>= 1 1) (not (>= 1 2))))

; Lists.
(is "second" (second '(a b c)) 'b)
(is "length" (length '(a b c)) 3)
(is "length-empty" (length nil) 0)
(is-list "reverse" (reverse '(a b c)) '(c b a))
(is-list "reverse-empty" (reverse nil) nil)
(is-list "append" (append '(a b) '(c d)) '(a b c d))
(is-list "append-empty-front" (append nil '(c)) '(c))
(is-list "append-empty-back" (append '(a) nil) '(a))
(is-list "map" (map (fn (n) (* n n)) '(1 2 3)) '(1 4 9))
(is-list "map-empty" (map not nil) nil)
(is "reduce" (reduce - 10 '(1 2 3)) 4)
(is "reduce-empty" (reduce - 10 nil) 10)
(expect "member?" (and (member? 'b '(a b c)) (member? 'c '(a b c))))
(expect "member?-not" (and (not (member? 'd '(a b c))) (not (member? 'a nil))))

; `map` applies its function from the first element on.
(def seen (vector 1))
(map (fn (x) (vector-set! seen 0 (pair x (vector-get seen 0)))) '(a b c))
(is-list "map-order" (vector-get seen 0) '(c b a))

; Lists far longer than the stack is deep.
(def count-down (fn (n list) (if (< 0 n) (count-down (- n 1) (pair n list)) list)))
(def long (count-down 100000 nil))
(is "long-length" (length long) 100000)
(is "long-reverse" (first (reverse long)) 100000)
(is "long-append" (length (append long long)) 200000)
(is "long-map" (length (map not long)) 100000)
(is "long-reduce" (reduce + 0 long) 5000050000)
(expect "long-member?" (member? 100000 long))

; Strings and bytevectors.
(expect "string=?" (and (string=? "" "") (string=? "abc" "abc")))
(expect "string=?-not"
        (and (not (string=? "abc" "abd")) (not (string=? "ab" "abc")) (not (string=? "a" ""))))
(is "string->bytes" (bytes-get (string->bytes "ab") 1) 98)
(is "string->bytes-length" (bytes-length (string->bytes "")) 0)
(is-string "string-append" (string-append "ab" "cd") "abcd")
(is-string "string-append-empty" (string-append "" "") "")
(is "string-hash" (string-hash "abc") (string-hash (string-append "ab" "c")))
(expect "string-hash-range"
        (let ((hash (string-hash "a rather long string, long enough to wrap many times over")))
          (and (>= hash 0) (<= hash 0x3FFFFFFF))))
(def target (string->bytes "......"))
(bytes-copy! (string->bytes "abc") target 2 2)
(is-string "bytes-copy!" (bytes->string target 6) "..ab..")

; Buffers.
(def b (buffer))
(is "buffer-empty" (buffer-length b) 0)
(is-string "buffer-empty-string" (buffer->string b) "")
(buffer-push! b 65)
(buffer-add-string! b "bc")
(buffer-add-bytes! b (string->bytes "de"))
(is-string "buffer-content" (buffer->string b) "Abcde")
(is "buffer-get" (buffer-get b 1) 98)
(buffer-set! b 0 97)
(is-string "buffer-set!" (buffer->string b) "abcde")
(is "buffer->bytes" (bytes-length (buffer->bytes b)) 5)
; One addition larger than twice the room there is.
(buffer-add-string! b "0123456789012345678901234567890123456789012345678901234567890123456789")
(is "buffer-grows-at-once" (buffer-length b) 75)
(is "buffer-grows-at-once-end" (buffer-get b 74) 57)
(is "buffer-grows-at-once-start" (buffer-get b 0) 97)
(def push-many
  (fn (buffer i count)
    (if (< i count)
        (do (buffer-push! buffer (remainder i 251))
            (push-many buffer (+ i 1) count)))))
(def holds-many?
  (fn (buffer i)
    (or (identical? i (buffer-length buffer))
        (and (identical? (buffer-get buffer i) (remainder i 251))
             (holds-many? buffer (+ i 1))))))
(def large (buffer))
(push-many large 0 100000)
(expect "buffer-many" (and (identical? (buffer-length large) 100000) (holds-many? large 0)))

; Numbers.
(is-string "integer->string-0" (integer->string 0) "0")
(is-string "integer->string-7" (integer->string 7) "7")
(is-string "integer->string-10" (integer->string 10) "10")
(is-string "integer->string-negative" (integer->string -305) "-305")
(is-string "integer->string-largest"
           (integer->string 1152921504606846975)
           "1152921504606846975")
(is-string "integer->string-smallest"
           (integer->string -1152921504606846976)
           "-1152921504606846976")

; Tables.
(def small (table))
(is "table-missing" (table-get small "a") nil)
(table-set! small "a" 1)
(table-set! small "b" 2)
(table-set! small "" 3)
(is "table-get" (table-get small "a") 1)
(is "table-get-other" (table-get small "b") 2)
(is "table-get-empty-key" (table-get small "") 3)
; By contents, not by identity.
(is "table-by-contents" (table-get small (string-append "" "a")) 1)
(table-set! small "a" 4)
(is "table-replace" (table-get small "a") 4)

(def fill-table
  (fn (table i count)
    (if (< i count)
        (do (table-set! table (integer->string i) i)
            (fill-table table (+ i 1) count)))))
(def table-holds?
  (fn (table i count)
    (or (identical? i count)
        (and (identical? (table-get table (integer->string i)) i)
             (table-holds? table (+ i 1) count)))))
(def big (table))
(fill-table big 0 5000)
(expect "table-many" (table-holds? big 0 5000))
(is "table-many-missing" (table-get big "5000") nil)
; Setting a key again does not count it again.
(fill-table big 0 5000)
(is "table-count" (vector-get big 0) 5000)

; Output.
(print "")
(print-error "")
(print "done\n")
