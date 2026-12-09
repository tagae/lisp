(def print-number
  (fn (n)
    (do (print (integer->string n))
        (print "\n"))))

; Prints the numbers from `n` down to 1.
(def count-down
  (fn (n)
    (if (< 0 n)
        (do (print-number n)
            (count-down (- n 1))))))

; Adds the numbers from 1 to `n` to `total`.
(def sum-to
  (fn (n total)
    (if (< 0 n)
        (sum-to (- n 1) (+ total n))
        total)))

(count-down 3)
(print-number (sum-to 1000000 0))
