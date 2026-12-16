(def print-number
  (fn [kernel n]
    (print kernel (integer->string n))
    (print kernel "\n")))

; Prints the numbers from `n` down to 1.
(def count-down
  (fn [kernel n]
    (cond ((< 0 n)
           (print-number kernel n)
           (count-down kernel (- n 1))))))

; Adds the numbers from 1 to `n` to `total`.
(def sum-to
  (fn [n total]
    (if (< 0 n)
        (sum-to (- n 1) (+ total n))
        total)))

(def main
  (fn [kernel arguments]
    (count-down kernel 3)
    (print-number kernel (sum-to 1000000 0))))
