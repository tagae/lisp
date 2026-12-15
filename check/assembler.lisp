; Checks the assembler (compiler/assembler.lisp), loaded after the prelude. The checks of the
; instructions of an architecture (check/<architecture>/instructions.lisp) come after these, in one
; program, and end it. A check that fails writes its name.

(def expect (fn [name holds] (if holds nil (print (string-append name "\n")))))
(def is-word (fn [name word expected] (expect name (identical? word expected))))

; The word of the instruction at `index` of linked code.
(def word-at (fn [code index] (read-32 code (* index 4))))

; Numbers as bytes.
(def bs (binary->bytes (little-64 0x123456789AB)))
(expect "little-64"
        (and (identical? (bytes-length bs) 8)
             (identical? (bytes-get bs 0) 0xAB)
             (identical? (bytes-get bs 5) 0x01)
             (identical? (bytes-get bs 7) 0)))
(expect "read-32" (identical? (read-32 bs 0) 0x456789AB))
(patch-32! bs 4 0xFEDCBA98)
(expect "patch-32!" (identical? (read-32 bs 4) 0xFEDCBA98))
(expect "align-up" (and (identical? (align-up 0 8) 0) (identical? (align-up 9 8) 16)))

; Binaries, of each kind of part.
(def joined (binary->bytes (list 1 nil (list (bytes 2) 4) (padded (string->bytes "a") 3))))
(expect "binary->bytes"
        (and (identical? (bytes-length joined) 7)
             (identical? (bytes-get joined 0) 1)
             (identical? (bytes-get joined 3) 4)
             (identical? (bytes-get joined 4) 97)
             (identical? (bytes-get joined 6) 0)))

; Data, aligned, at its label, and code that is nothing.
(def first-datum (label))
(def second-datum (label))
(def laid-out
  (assemble (list (data first-datum 1 (bytes 3))
                  nil
                  (list nil 0x12345678)
                  (data second-datum 8 (bytes 1)))))
(expect "data"
        (and (identical? (bytes-length (assembly-data laid-out)) 9)
             (identical? (label-address second-datum 0 0) 8)
             (identical? (bytes-length (assembly-code laid-out)) 4)))
