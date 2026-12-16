(def square
  (fn [n] (* n n)))

(def sum-of-squares
  (fn [a b] (+ (square a) (square b))))

; `print` takes a string, so a number is converted first. The body runs both in order.
(def print-number
  (fn [kernel n]
    (print kernel (integer->string n))
    (print kernel "\n")))

(def main
  (fn [kernel arguments]
    (print-number kernel (square 7))
    (print-number kernel (sum-of-squares 3 4))))
