; The special forms. The prelude is loaded before it. A check that fails writes its name, and the
; program ends with `done`.

(def expect (fn (name holds) (if holds nil (print name))))

(expect "quote\n" (identical? 'a (first '(a b))))
(expect "if-true\n" (identical? (if 0 1 2) 1))
(expect "if-false\n" (identical? (if nil 1 2) 2))
(expect "if-no-else\n" (identical? (if nil 1) nil))
(expect "fn-body\n" (identical? ((fn () 1 2)) 2))
(expect "let-body\n" (identical? (let ((a 1)) a 2) 2))
(expect "cond-body\n" (identical? (cond (nil 1 2) (t 3 4)) 4))
(expect "and\n" (identical? (and 1 2) 2))
(expect "and-empty\n" (identical? (and) t))
(expect "or\n" (identical? (or nil 2) 2))
(expect "or-empty\n" (identical? (or) nil))
(expect "cond\n" (identical? (cond (nil 1) (t 2)) 2))
(expect "cond-none\n" (identical? (cond (nil 1)) nil))
(expect "t\n" (identical? t 't))
(expect "nil\n" (identical? '() nil))

(def x 'global)
(expect "let" (identical? (let ((x 1) (y x)) y) 'global))

(def adder (fn (a) (fn (b) (+ a b))))
(expect "closure\n" (identical? ((adder 1) 2) 3))

(def literal (fn () "literal"))
(expect "same-literal\n" (identical? (literal) (literal)))
(expect "other-literal\n" (if (identical? "literal" "literal") nil t))

; A name in place of the parameters takes all the arguments, as a list.
(def all (fn arguments arguments))
(expect "rest-none\n" (identical? (all) nil))
(expect "rest-some\n"
        (let ((three (all 1 'b "c")))
          (and (identical? (length three) 3)
               (identical? (first three) 1)
               (identical? (second three) 'b))))
(def keep (fn arguments (fn () arguments)))
(expect "rest-captured\n" (identical? (second ((keep 1 2))) 2))
(def ping (fn arguments (if (< 0 (first arguments)) (pong (- (first arguments) 1)) arguments)))
(def pong (fn (n) (ping n 'a 'b)))
(expect "rest-tail-call\n" (identical? (length (ping 1000000)) 3))

; Left to right: this writes 123.
(let () (print "1") ((let () (print "2") (fn (a b) nil)) (print "3") nil))
(print "\n")

; Loops far deeper than any stack.
(def sum (fn (n total) (if (< 0 n) (sum (- n 1) (+ total n)) total)))
(expect "tail-call\n" (identical? (sum 1000000 0) 500000500000))
(def even (fn (n) (cond ((identical? n 0) t) (t (odd (- n 1))))))
(def odd (fn (n) (and (< 0 n) (even (- n 1)))))
(expect "mutual-tail-call\n" (even 100000))

; Recursion that is not in tail position.
(def range (fn (n) (if (< 0 n) (pair n (range (- n 1))) nil)))
(def deep-length (fn (list) (if list (+ 1 (deep-length (rest list))) 0)))
(expect "recursion\n" (identical? (deep-length (range 3000)) 3000))

(print "done\n")
