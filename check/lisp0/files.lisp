; The primitives on files, with the first argument as the path of a file to write. The prelude is
; loaded before it. A check that fails writes its name, and the program ends with `done`.

(def expect (fn [name holds] (if holds nil (note name))))

(def fill
  (fn [buffer i]
    (cond ((< i (bytes-length buffer))
           (bytes-set! buffer i (remainder i 256))
           (fill buffer (+ i 1)))
          (t buffer))))
(def filled
  (fn [buffer i]
    (or (identical? i (bytes-length buffer))
        (and (identical? (bytes-get buffer i) (remainder i 256))
             (filled buffer (+ i 1))))))

(def check-files
  (fn [kernel path]
    ; Every byte, and more than any buffer on the way holds.
    (expect "write-file-value\n"
            (identical? (write-file kernel path (fill (bytes 200000) 0)) nil))
    (let [back (read-file kernel path)]
      (expect "read-file\n" (and (identical? (bytes-length back) 200000) (filled back 0))))

    (write-file kernel path (fill (bytes 3) 0))
    (expect "write-file-empties\n" (identical? (bytes-length (read-file kernel path)) 3))
    (write-file kernel path (bytes 0))
    (expect "empty-file\n" (identical? (bytes-length (read-file kernel path)) 0))))

(def main
  (fn [kernel arguments]
    (check-files kernel (first arguments))
    (report kernel)))
