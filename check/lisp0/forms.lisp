; The special forms. A check that fails writes its name, and the program ends with `done`.

(def copy
  (fn (string buffer i)
    (if (< i (string-length string))
        (do (bytes-set! buffer i (string-byte string i))
            (copy string buffer (+ i 1)))
        buffer)))
(def say (fn (string) (write 1 (copy string (bytes (string-length string)) 0))))
(def expect (fn (name holds) (if holds nil (say name))))

(expect "quote\n" (identical? 'a (first '(a b))))
(expect "if-true\n" (identical? (if 0 1 2) 1))
(expect "if-false\n" (identical? (if nil 1 2) 2))
(expect "if-no-else\n" (identical? (if nil 1) nil))
(expect "do\n" (identical? (do 1 2) 2))
(expect "do-empty\n" (identical? (do) nil))
(expect "and\n" (identical? (and 1 2) 2))
(expect "and-empty\n" (identical? (and) t))
(expect "or\n" (identical? (or nil 2) 2))
(expect "or-empty\n" (identical? (or) nil))
(expect "cond\n" (identical? (cond (nil 1) (t 2 3)) 3))
(expect "cond-none\n" (identical? (cond (nil 1)) nil))
(expect "t\n" (identical? t 't))
(expect "nil\n" (identical? '() nil))

(def x 'global)
(expect "let" (identical? (let ((x 1) (y x)) y) 'global))
(set! x 'changed)
(expect "set\n" (identical? x 'changed))

(def adder (fn (a) (fn (b) (+ a b))))
(expect "closure\n" (identical? ((adder 1) 2) 3))

(def literal (fn () "literal"))
(expect "same-literal\n" (identical? (literal) (literal)))
(expect "other-literal\n" (if (identical? "literal" "literal") nil t))

; Left to right: this writes 123.
(do (say "1") ((do (say "2") (fn (a b) nil)) (say "3") nil))
(say "\n")

; Loops far deeper than any stack.
(def sum (fn (n total) (if (< 0 n) (sum (- n 1) (+ total n)) total)))
(expect "tail-call\n" (identical? (sum 1000000 0) 500000500000))
(def even (fn (n) (cond ((identical? n 0) t) (t (odd (- n 1))))))
(def odd (fn (n) (and (< 0 n) (even (- n 1)))))
(expect "mutual-tail-call\n" (even 100000))

; Recursion that is not in tail position.
(def range (fn (n) (if (< 0 n) (pair n (range (- n 1))) nil)))
(def length (fn (list) (if list (+ 1 (length (rest list))) 0)))
(expect "recursion\n" (identical? (length (range 3000)) 3000))

(say "done\n")
