; The primitives on files, with the first argument as the path of a file to write. A check that
; fails writes its name, and the program ends with `done`.

(def copy
  (fn (string buffer i)
    (if (< i (string-length string))
        (do (bytes-set! buffer i (string-byte string i))
            (copy string buffer (+ i 1)))
        buffer)))
(def say (fn (string) (write 1 (copy string (bytes (string-length string)) 0))))
(def expect (fn (name holds) (if holds nil (say name))))

(def fill
  (fn (buffer i)
    (if (< i (bytes-length buffer))
        (do (bytes-set! buffer i (remainder i 256))
            (fill buffer (+ i 1)))
        buffer)))
(def filled
  (fn (buffer i)
    (or (identical? i (bytes-length buffer))
        (and (identical? (bytes-get buffer i) (remainder i 256))
             (filled buffer (+ i 1))))))

(def path (first (arguments)))

; Every byte, and more than any buffer on the way holds.
(expect "write-file-value\n" (identical? (write-file path (fill (bytes 200000) 0)) nil))
(def back (read-file path))
(expect "read-file\n" (and (identical? (bytes-length back) 200000) (filled back 0)))

(write-file path (fill (bytes 3) 0))
(expect "write-file-empties\n" (identical? (bytes-length (read-file path)) 3))
(write-file path (bytes 0))
(expect "empty-file\n" (identical? (bytes-length (read-file path)) 0))

(say "done\n")
