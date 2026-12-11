; The primitives on files, with the first argument as the path of a file to write. The prelude is
; loaded before it. A check that fails writes its name, and the program ends with `done`.

(def expect (fn (name holds) (if holds nil (print name))))

(def fill
  (fn (buffer i)
    (cond ((< i (bytes-length buffer))
           (bytes-set! buffer i (remainder i 256))
           (fill buffer (+ i 1)))
          (t buffer))))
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

(print "done\n")
