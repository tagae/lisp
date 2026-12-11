; What the checks use besides the prelude, which the compiler does without. It is loaded after the
; prelude, before each check program.

; (f (f (f initial first) second) ...)
(def reduce
  (fn (f initial list)
    (if list (reduce f (f initial (first list)) (rest list)) initial)))

; Truncates toward zero, as `quotient` does, so it has the sign of `a`.
(def remainder (fn (a b) (- a (* (quotient a b) b))))

(def string-append
  (fn (a b)
    (let ((joined (bytes (+ (string-length a) (string-length b)))))
      (string-copy! a joined 0)
      (string-copy! b joined (string-length a))
      (bytes->string joined (bytes-length joined)))))

; The digits of a number that is 0 or less, before `digits`. Going down from 0 rather than up covers
; the smallest fixnum, which has no positive counterpart.
(def decimal-digits
  (fn (number digits)
    (let ((more (pair (- 48 (remainder number 10)) digits))
          (left (quotient number 10)))
      (if (identical? left 0) more (decimal-digits left more)))))

(def push-all!
  (fn (buffer list)
    (cond (list
           (buffer-push! buffer (first list))
           (push-all! buffer (rest list))))))

(def integer->string
  (fn (number)
    (let ((text (buffer)))
      (if (< number 0) (buffer-push! text 45))
      (push-all! text (decimal-digits (if (< number 0) number (- 0 number)) nil))
      (buffer->string text))))
