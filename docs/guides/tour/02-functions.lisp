(def square
  (fn (n) (* n n)))

(def sum-of-squares
  (fn (a b) (+ (square a) (square b))))

; `print` takes a string, so a number is converted first. `do` runs expressions one after another.
(def print-number
  (fn (n)
    (do (print (integer->string n))
        (print "\n"))))

(print-number (square 7))
(print-number (sum-of-squares 3 4))
