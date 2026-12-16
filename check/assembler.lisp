; Checks the assembler (compiler/assembler.lisp), loaded after the prelude. The checks of the
; instructions of an architecture (check/<architecture>/instructions.lisp) come after these, in one
; program, which reports them all. A check that fails writes its name.

(def is-word (fn [name word expected] (expect name (identical? word expected))))

; The word of the instruction at `index` of linked code.
(def word-at
  (fn [code index]
    (let [at (* index 4)]
      (+ (+ (bytes-get code at) (shift-left (bytes-get code (+ at 1)) 8))
         (+ (shift-left (bytes-get code (+ at 2)) 16) (shift-left (bytes-get code (+ at 3)) 24))))))

; Numbers as bytes.
(def bs (binary->bytes (little-64 0x123456789AB)))
(def number-bytes-checks
  (list (expect "little-64"
                (and (identical? (bytes-length bs) 8)
                     (identical? (bytes-get bs 0) 0xAB)
                     (identical? (bytes-get bs 5) 0x01)
                     (identical? (bytes-get bs 7) 0)))
        (is-word "little-32" (word-at (bytes (little-32 0x3FEDCBA98)) 0) 0xFEDCBA98)
        (expect "align-up" (and (identical? (align-up 0 8) 0) (identical? (align-up 9 8) 16)))))

; Binaries, of each kind of part.
(def joined (binary->bytes (list 1 nil (list (zeros 2) 4) (padded (string->bytes "a") 3))))
(def binary-checks
  (list (expect "binary->bytes"
                (and (identical? (bytes-length joined) 7)
                     (identical? (bytes-get joined 0) 1)
                     (identical? (bytes-get joined 3) 4)
                     (identical? (bytes-get joined 4) 97)
                     (identical? (bytes-get joined 6) 0)))))

; Data, aligned, at its label, and code that is nothing.
(def first-datum (label))
(def second-datum (label))
(def laid-out
  (assemble 'macos
            (list (list (data first-datum 1 (zeros 3))
                        nil
                        (list nil 0x12345678)
                        (data second-datum 8 (bytes '(5)))))))
(def laid-data (assembly-data laid-out))
(def second-place (place-of second-datum (nth (first (first laid-out)) 4) nil))
(def data-checks
  (list (expect "data"
                (and (identical? (assembly-code-length laid-out) 4)
                     (identical? (bytes-length laid-data) 9)
                     (identical? (bytes-get laid-data 8) 5)
                     (identical? (rest second-place) 8)))))

; What differs between the systems.
(def system-word
  (fn [system] (word-at (link (assemble system (list (per-system 1 (list 2)))) 0 0) 0)))
(def per-system-checks
  (list (is-word "per-system-macos" (system-word 'macos) 1)
        (is-word "per-system-linux" (system-word 'linux) 2)))

(def assembler-checks (list number-bytes-checks binary-checks data-checks per-system-checks))
