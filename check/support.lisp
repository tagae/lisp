; What the checks use besides the prelude, which the compiler does without. It is loaded after the
; prelude, before each check program.

; (f (f (f initial first) second) ...)
(def reduce
  (fn [f initial list]
    (if list (reduce f (f initial (first list)) (rest list)) initial)))

; Truncates toward zero, as `quotient` does, so it has the sign of `a`.
(def remainder (fn [a b] (- a (* (quotient a b) b))))

(def string-append
  (fn [a b]
    (list->string (string-onto a (string-length a) (string-onto b (string-length b) nil)))))

; The digits of a number that is 0 or less, before `digits`. Going down from 0 rather than up covers
; the smallest fixnum, which has no positive counterpart.
(def decimal-digits
  (fn [number digits]
    (let [more (pair (- 48 (remainder number 10)) digits)
          left (quotient number 10)]
      (if (identical? left 0) more (decimal-digits left more)))))

(def integer->string
  (fn [number]
    (if (< number 0)
        (list->string (pair 45 (decimal-digits number nil)))
        (list->string (decimal-digits (- 0 number) nil)))))

; Whether a value has the shape and contents of a datum: a list, a symbol, an integer, a string or
; nil. Lisp-0 cannot tell a string from a bytevector or a function, so where the datum is a string,
; the value must be one.
(def as-stated?
  (fn [value datum]
    (cond ((pair? datum)
           (and (pair? value)
                (as-stated? (first value) (first datum))
                (as-stated? (rest value) (rest datum))))
          ((or (symbol? datum) (integer? datum) (not datum)) (identical? value datum))
          ((or (pair? value) (symbol? value) (integer? value) (not value)) nil)
          (t (string=? value datum)))))

; What the examples of a specification run for a value that they state (see examples).
(def expect-value
  (fn [kernel value datum]
    (if (as-stated? value datum) nil (print kernel "the value differs\n"))))

; A check gives its name if it finds something wrong, and else `nil`. The checks of a program are in
; lists, which its `main` reports.
(def expect (fn [name holds] (if holds nil name)))
(def is (fn [name x y] (expect name (identical? x y))))

; Writes the names of the checks that failed, which are in lists within `findings`.
(def report-findings
  (fn [kernel findings]
    (cond ((pair? findings)
           (report-findings kernel (first findings))
           (report-findings kernel (rest findings)))
          (findings (print kernel (string-append findings "\n"))))))
(def report
  (fn [kernel findings]
    (report-findings kernel findings)
    (print kernel "done\n")))
