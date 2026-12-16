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
    (let [joined (bytes (+ (string-length a) (string-length b)))]
      (string-copy! a joined 0)
      (string-copy! b joined (string-length a))
      (bytes->string joined (bytes-length joined)))))

; The digits of a number that is 0 or less, before `digits`. Going down from 0 rather than up covers
; the smallest fixnum, which has no positive counterpart.
(def decimal-digits
  (fn [number digits]
    (let [more (pair (- 48 (remainder number 10)) digits)
          left (quotient number 10)]
      (if (identical? left 0) more (decimal-digits left more)))))

(def push-all!
  (fn [buffer list]
    (cond (list
           (buffer-push! buffer (first list))
           (push-all! buffer (rest list))))))

; Whether a value has the shape and contents of a datum: a list, a symbol, an integer, a string or
; nil. Lisp-0 cannot tell a string from a bytevector, an array or a function, so where the datum is
; a string, the value must be one.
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

; What the checks at top level find wrong, as text. They have no kernel to write it with, so they
; note it here, and `main` reports it.
(def findings (buffer))
(def note (fn [string] (buffer-add-bytes! findings (string->bytes string))))
(def report
  (fn [kernel]
    (write kernel 1 (buffer->bytes findings))
    (print kernel "done\n")))

(def integer->string
  (fn [number]
    (let [text (buffer)]
      (if (< number 0) (buffer-push! text 45))
      (push-all! text (decimal-digits (if (< number 0) number (- 0 number)) nil))
      (buffer->string text))))
