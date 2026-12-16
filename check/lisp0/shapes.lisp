; Shapes that a compiler is likely to treat apart: large frames, many captured values and arguments,
; tail calls between functions of different sizes, and names that shadow primitives. The prelude is
; loaded before it. A check that fails writes its name, and the program ends with `done`.

; More bindings than a short offset reaches, and a `let` among the operands of another call.
(def many-locals
  (fn []
    (let [
      a0 0 a1 1 a2 2 a3 3 a4 4 a5 5 a6 6 a7 7 a8 8 a9 9 a10 10 a11 11
      a12 12 a13 13 a14 14 a15 15 a16 16 a17 17 a18 18 a19 19 a20 20 a21 21
      a22 22 a23 23 a24 24 a25 25 a26 26 a27 27 a28 28 a29 29 a30 30 a31 31
      a32 32 a33 33 a34 34 a35 35 a36 36 a37 37 a38 38 a39 39]
      (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+
      (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ 0 a0) a1) a2) a3) a4) a5) a6) a7) a8) a9) a10) a11) a12)
      a13) a14) a15) a16) a17) a18) a19) a20) a21) a22) a23) a24) a25) a26) a27) a28) a29) a30)
      a31) a32) a33) a34) a35) a36) a37) a38) a39))))
(def locals-checks
  (list (is "many-locals" (many-locals) 780)
        (is "let-among-operands" (+ 1 (+ (let [x 2 y 3] (+ x y)) (let [z 4] z))) 10)))

; More captured values than a short offset reaches.
(def make-sum
  (fn []
    (let [
      a0 0 a1 1 a2 2 a3 3 a4 4 a5 5 a6 6 a7 7 a8 8 a9 9 a10 10 a11 11
      a12 12 a13 13 a14 14 a15 15 a16 16 a17 17 a18 18 a19 19 a20 20 a21 21
      a22 22 a23 23 a24 24 a25 25 a26 26 a27 27 a28 28 a29 29 a30 30 a31 31
      a32 32 a33 33 a34 34 a35 35 a36 36 a37 37 a38 38 a39 39]
      (fn []
        (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+
        (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ 0 a0) a1) a2) a3) a4) a5) a6) a7) a8) a9) a10) a11)
        a12) a13) a14) a15) a16) a17) a18) a19) a20) a21) a22) a23) a24) a25) a26) a27) a28)
        a29) a30) a31) a32) a33) a34) a35) a36) a37) a38) a39)))))
(def capture-checks
  (list (is "many-captured" ((make-sum)) 780)))

; More parameters than registers, in order.
(def many-parameters
  (fn [
      a0 a1 a2 a3 a4 a5 a6 a7 a8 a9 a10 a11 a12 a13 a14 a15 a16 a17 a18 a19 a20 a21 a22 a23 a24
      a25 a26 a27 a28 a29 a30 a31 a32 a33 a34 a35 a36 a37 a38 a39]
    (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+ (+
    (+ (+ (+ (+ (+ (+ (+ (+ (+ 0 a0) a1) a2) a3) a4) a5) a6) a7) a8) a9) a10) a11) a12) a13)
    a14) a15) a16) a17) a18) a19) a20) a21) a22) a23) a24) a25) a26) a27) a28) a29) a30) a31)
    a32) a33) a34) a35) a36) a37) a38) a39)))
(def parameter-checks
  (list (is "many-parameters"
            (many-parameters
              0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31
              32 33 34 35 36 37 38 39)
            780)
        (is "parameter-order" ((fn [a b c d e f g h i j] (- (- j a) b)) 1 2 3 4 5 6 7 8 9 10) 7)))

; Tail calls that leave more and fewer arguments than there were, many times over.
(def grow
  (fn [n]
    (if (< 0 n) (shrink n 1 2 3 4 5 6 7) 'grown)))
(def shrink
  (fn [n a b c d e f g]
    (if (identical? (+ (+ (+ a b) (+ c d)) (+ (+ e f) g)) 28) (grow (- n 1)) 'lost)))
(def tail-call-checks
  (list (is "tail-calls-of-different-sizes" (grow 100000) 'grown)))

; A tail call of a closure that captures, of the result of a call, and of a primitive as a value.
(def adder (fn [n] (fn [m] (+ n m))))
(def tail-closure (fn [n] ((adder n) 1)))
(def apply-last (fn [f a b] (f a b)))
(def computed-call-checks
  (list (is "tail-call-of-a-result" (tail-closure 5) 6)
        (is "tail-call-of-a-primitive" (apply-last - 9 4) 5)))

; Captures through several functions, and from `let`s around them.
(def deep
  (fn [a]
    (let [b (+ a 1)]
      (fn [c]
        (let [d (+ c 1)]
          (fn [e] (+ (+ a b) (+ (+ c d) e))))))))
(def nesting-checks
  (list (is "nested-captures" (((deep 1) 3) 10) 20)))

; A local name hides a primitive, and a primitive is a value like any other.
(def shadowing-checks
  (list (is "shadowed-primitive" (let [pair -] (pair 5 3)) 2)
        (is "shadowed-by-parameter" ((fn [first] (first 5 3)) +) 8)
        (is "captured-shadow" ((let [rest 4] (fn [] rest))) 4)
        (is "primitive-identity" first first)
        (is "map-primitive" (first (rest (map first '((1) (2))))) 2)
        (is "map-symbol" (first (map symbol '("a"))) 'a)))

; Quoted data: each literal is one object, and its symbols are the symbols.
(def literal (fn [] '(a (b "c" -7) () d)))
(def literal-checks
  (list (is "literal-identity" (literal) (literal))
        (is "literal-symbol" (first (literal)) 'a)
        (is "literal-nested" (first (first (rest (literal)))) 'b)
        (expect "literal-string" (string=? (second (second (literal))) "c"))
        (is "literal-number" (first (rest (rest (second (literal))))) -7)
        (is "literal-nil" (first (rest (rest (literal)))) nil)
        (is "literal-length" (length (literal)) 4)
        (is "quoted-quote" (first ''x) 'quote)
        (expect "distinct-literals" (if (identical? '(1) '(1)) nil t))
        (is "interned" (symbol "a") (first (literal)))))

; Branches in tail position and out of it.
(def pick (fn [n] (cond ((identical? n 0) (and)) ((identical? n 1) (and n nil n)) (t (or nil n)))))
(def no-clause (fn [] (cond (nil 1))))
(def branch-checks
  (list (is "tail-and-empty" (pick 0) t)
        (is "tail-and-short" (pick 1) nil)
        (is "tail-or" (pick 2) 2)
        (is "value-and" (pair? (and t (pair 1 2))) t)
        (is "tail-no-clause" (no-clause) nil)))

; Large and negative constants.
(def constant-checks
  (list (is "large-constant" (+ 1152921504606846975 -1152921504606846976) -1)
        (is "halfword-constants" (+ 0x123456789ABCDE -0x123456789ABCDD) 1)))

(def main
  (fn [kernel arguments]
    (report kernel
            (list locals-checks
                  capture-checks
                  parameter-checks
                  tail-call-checks
                  computed-call-checks
                  nesting-checks
                  shadowing-checks
                  literal-checks
                  branch-checks
                  constant-checks))))
