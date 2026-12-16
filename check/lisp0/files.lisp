; The primitives on files, with the first argument as the path of a file to write. The prelude is
; loaded before it. A check that fails writes its name, and the program ends with `done`.

; The numbers from 0 on, by their low byte.
(def counting-onto
  (fn [count tail]
    (if (< 0 count) (counting-onto (- count 1) (pair (remainder (- count 1) 256) tail)) tail)))
(def counting (fn [count] (bytes (counting-onto count nil))))
(def counts?
  (fn [bytes i]
    (or (identical? i (bytes-length bytes))
        (and (identical? (bytes-get bytes i) (remainder i 256))
             (counts? bytes (+ i 1))))))

; What is read back after the bytes are written.
(def written-back
  (fn [kernel path bytes]
    (write-file kernel path bytes)
    (read-file kernel path)))

(def main
  (fn [kernel arguments]
    (let [path (first arguments)
          ; Every byte, and more than is read at once.
          large (written-back kernel path (counting 200000))
          small (written-back kernel path (counting 3))
          empty (written-back kernel path (bytes nil))]
      (report kernel
              (list (expect "read-file"
                            (and (identical? (bytes-length large) 200000) (counts? large 0)))
                    (expect "write-file-empties"
                            (and (identical? (bytes-length small) 3) (counts? small 0)))
                    (is "empty-file" (bytes-length empty) 0)
                    (is "write-file-value" (write-file kernel path (bytes nil)) nil))))))
