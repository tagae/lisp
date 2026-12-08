; The primitives on values. The prelude is loaded before it. A check that fails writes its name, and
; the program ends with `done`.

(def expect (fn (name holds) (if holds nil (print name))))
(def is (fn (name x y) (expect name (identical? x y))))

; Pairs.
(is "first\n" (first (pair 1 2)) 1)
(is "rest\n" (rest (pair 1 2)) 2)
(is "first-nil\n" (first nil) nil)
(is "rest-nil\n" (rest nil) nil)
(expect "pair?\n" (pair? (pair nil nil)))
(expect "pair?-nil\n" (not (pair? nil)))
(expect "identical?-pairs\n" (not (identical? (pair 1 2) (pair 1 2))))

; Types.
(expect "symbol?\n" (and (symbol? 'a) (symbol? t) (not (symbol? nil)) (not (symbol? "a"))))
(expect "string?\n" (and (string? "") (not (string? 'a)) (not (string? (bytes 0)))))
(expect "bytes?\n" (and (bytes? (bytes 0)) (not (bytes? "")) (not (bytes? (vector 0)))))
(expect "vector?\n" (and (vector? (vector 0)) (not (vector? nil)) (not (vector? (bytes 0)))))
(expect "integer?\n" (and (integer? 0) (integer? -1) (not (integer? nil)) (not (integer? "1"))))

; Arithmetic.
(is "+\n" (+ 1 2) 3)
(is "+-negative\n" (+ 1 -3) -2)
(is "-\n" (- 1 2) -1)
(is "*\n" (* 3 4) 12)
(is "*-negative-first\n" (* -3 4) -12)
(is "*-negative-second\n" (* 3 -4) -12)
(is "*-negatives\n" (* -3 -4) 12)
(is "*-zero\n" (* 0 -4) 0)
(is "quotient\n" (quotient 7 2) 3)
(is "quotient-negative-dividend\n" (quotient -7 2) -3)
(is "quotient-negative-divisor\n" (quotient 7 -2) -3)
(is "quotient-negatives\n" (quotient -7 -2) 3)
(is "remainder\n" (remainder 7 2) 1)
(is "remainder-negative-dividend\n" (remainder -7 2) -1)
(is "remainder-negative-divisor\n" (remainder 7 -2) 1)
(is "remainder-negatives\n" (remainder -7 -2) -1)
(expect "<\n" (and (< 1 2) (not (< 2 1)) (not (< 1 1)) (< -1 0) (not (< 0 -1)) (< -2 -1)))

(def largest 1152921504606846975)
(def smallest -1152921504606846976)
(expect "<-extremes\n" (and (< smallest largest) (not (< largest smallest))))
(is "+-extremes\n" (+ largest smallest) -1)
(is "*-extreme\n" (* smallest 1) smallest)
(is "*-to-smallest\n" (* 576460752303423488 -2) smallest)
(is "quotient-extreme\n" (quotient smallest 2) -576460752303423488)
(is "quotient-by-smallest\n" (quotient smallest smallest) 1)
(is "remainder-extreme\n" (remainder smallest -1) 0)

; Bits.
(is "bit-and\n" (bit-and 12 10) 8)
(is "bit-or\n" (bit-or 12 10) 14)
(is "bit-and-negative\n" (bit-and -1 5) 5)
(is "bit-or-negative\n" (bit-or -8 7) -1)
(is "shift-left\n" (shift-left 3 4) 48)
(is "shift-left-negative\n" (shift-left -3 4) -48)
(is "shift-left-to-smallest\n" (shift-left -1 60) smallest)
(is "shift-left-zero\n" (shift-left 0 63) 0)
(is "shift-right\n" (shift-right 7 1) 3)
(is "shift-right-negative\n" (shift-right -7 1) -4)
(is "shift-right-all\n" (shift-right largest 63) 0)
(is "shift-right-all-negative\n" (shift-right -1 63) -1)
(is "shift-right-nothing\n" (shift-right smallest 0) smallest)

; Strings.
(is "string-length\n" (string-length "abc") 3)
(is "string-length-empty\n" (string-length "") 0)
(is "string-byte\n" (string-byte "abc" 1) 98)
(is "string-byte-escape\n" (string-byte "\n" 0) 10)

; Bytevectors.
(def b (bytes 3))
(is "bytes-length\n" (bytes-length b) 3)
(is "bytes-zero\n" (bytes-get b 2) 0)
(is "bytes-set!-value\n" (bytes-set! b 0 65) nil)
(bytes-set! b 1 0)
(bytes-set! b 2 255)
(is "bytes-get\n" (bytes-get b 0) 65)
(is "bytes-get-255\n" (bytes-get b 2) 255)
(def s (bytes->string b 2))
(expect "bytes->string\n" (and (string? s) (identical? (string-length s) 2)))
(is "bytes->string-content\n" (string-byte s 0) 65)
(is "bytes->string-nul\n" (string-byte s 1) 0)
(is "bytes->string-empty\n" (string-length (bytes->string b 0)) 0)
(expect "bytes->string-new\n" (not (identical? (bytes->string b 1) (bytes->string b 1))))
(bytes-set! b 0 66)
(is "bytes->string-copy\n" (string-byte s 0) 65)

; Vectors.
(def v (vector 3))
(is "vector-length\n" (vector-length v) 3)
(is "vector-nil\n" (vector-get v 2) nil)
(is "vector-set!-value\n" (vector-set! v 2 v) nil)
(is "vector-get\n" (vector-get v 2) v)
(is "vector-empty\n" (vector-length (vector 0)) 0)

; Symbols.
(def abc (bytes 3))
(bytes-set! abc 0 97)
(bytes-set! abc 1 98)
(bytes-set! abc 2 99)
(is "symbol\n" (symbol (bytes->string abc 3)) 'abc)
(is "symbol-name\n" (symbol-name 'abc) (symbol-name 'abc))
(is "symbol-name-length\n" (string-length (symbol-name 'abc)) 3)
(def name (bytes->string abc 2))
(expect "symbol-name-copy\n" (not (identical? (symbol-name (symbol name)) name)))
(expect "symbol-nil\n" (and (symbol? (symbol "nil")) (not (identical? (symbol "nil") nil))))

; A primitive is a value.
(def apply2 (fn (f x y) (f x y)))
(is "primitive-value\n" (apply2 + 1 2) 3)

(print "done\n")
