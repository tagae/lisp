; Checks the assembler (compiler/assembler.lisp), loaded after the prelude. The words that are
; expected are those that another assembler makes. A check that fails writes its name, and the
; program ends with `done`.

(def expect (fn (name holds) (if holds nil (print (string-append name "\n")))))
(def is-word (fn (name word expected) (expect name (identical? word expected))))

; The word of the instruction at `index` of linked code.
(def word-at (fn (code index) (read-32 code (* index 4))))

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

; Instructions without labels.
(is-word "movz" (movz 0 1 0) 0xD2800020)
(is-word "movz-x16" (movz 16 4 0) 0xD2800090)
(is-word "movz-shifted" (movz 3 0xFFFF 3) 0xD2FFFFE3)
(is-word "movk" (movk 5 0x1234 1) 0xF2A24685)
(is-word "add" (add-immediate 1 2 4095) 0x913FFC41)
(is-word "subs" (subtract-immediate-flags 19 19 1) 0xF1000673)
(is-word "strb" (store-8 3 1 0) 0x39000023)
(is-word "strb-offset" (store-8 30 29 4095) 0x393FFFBE)
(is-word "svc" (supervisor-call 0x80) 0xD4001001)

; The code of linked code, at 0x100004000 with the data at 0x100008000.
(def linked (fn (code) (link (assemble code) 0x100004000 0x100008000)))

; Branches forward and backward.
(def back (label))
(def ahead (label))
(def far-ahead (label))
(def branches
  (linked (list back
                (branch ahead)
                (branch back)
                ahead
                (branch-if condition-not-equal back)
                (branch-if condition-equal far-ahead)
                far-ahead)))
(is-word "b-forward" (word-at branches 0) 0x14000002)
(is-word "b-backward" (word-at branches 1) 0x17FFFFFF)
(is-word "b.ne" (word-at branches 2) 0x54FFFFC1)
(is-word "b.eq" (word-at branches 3) 0x54000020)

; Addresses: `adrp` and `add`, with the page ahead, behind, and the same.
(def reach
  (fn (data-offset code-address data-address)
    (let ((target (label)))
      (link (assemble (list (data (label) 1 (bytes data-offset))
                            (data target 1 (bytes 0))
                            (address 1 target)))
            code-address
            data-address))))
(def forward (reach 0x10 0x100000FF8 0x100004000))
(is-word "adrp-forward" (word-at forward 0) 0x90000021)
(is-word "add-forward" (word-at forward 1) 0x91004021)
(def backward (reach 0xFFC 0x100008000 0x100004000))
(is-word "adrp-backward" (word-at backward 0) 0x90FFFFE1)
(is-word "add-backward" (word-at backward 1) 0x913FF021)
(def next-page (reach 0 0x100000000 0x100001000))
(is-word "adrp-one-page" (word-at next-page 0) 0xB0000001)
(def same-page (reach 8 0x100000000 0x100000000))
(is-word "adrp-same-page" (word-at same-page 0) 0x90000001)
(is-word "add-same-page" (word-at same-page 1) 0x91002021)

; Data, aligned, at its label, and code that is nothing.
(def first-datum (label))
(def second-datum (label))
(def laid-out
  (assemble (list (data first-datum 1 (bytes 3))
                  nil
                  (list nil (movz 0 1 0))
                  (data second-datum 8 (bytes 1)))))
(expect "data"
        (and (identical? (bytes-length (assembly-data laid-out)) 9)
             (identical? (label-address second-datum 0 0) 8)
             (identical? (bytes-length (assembly-code laid-out)) 4)))

; Between registers, shifts, loads and stores, and the rest.
(def compare-words
  (fn (words expected index)
    (cond (words
           (expect (string-append "word-" (integer->string index))
                   (identical? (first words) (first expected)))
           (compare-words (rest words) (rest expected) (+ index 1))))))
(compare-words
  (list (add 1 2 3)
        (subtract 1 2 3)
        (compare 2 3)
        (bitwise-and 1 2 3)
        (bitwise-or 1 2 3)
        (move 29 28)
        (multiply 1 2 3)
        (divide 1 2 3)
        (multiply-subtract 1 2 3 4)
        (shift-left-register 1 2 3)
        (shift-right-register 1 2 3)
        (shift-right-immediate 1 2 3)
        (shift-left-immediate 1 2 3)
        (shift-right-signed-immediate 1 2 3)
        (low-bits 9 28 3)
        (subtract-immediate 1 2 100)
        (compare-immediate 3 7)
        (load 1 2 32760)
        (store 1 2 8)
        (load 1 2 -256)
        (store 1 2 255)
        (store-moving-first 30 28 -8)
        (load-moving-after 29 28 8)
        (store-moving-after 11 10 -8)
        (load-8 1 2 5)
        (load-8 1 2 -3)
        (store-8 1 2 -3)
        (skip-if-zero 9)
        (call-register 9)
        (jump-register 9)
        (return)
        (select 0 9 10 condition-below)
        (load 0 31 0)
        (add-immediate 1 31 8))
  '(0x8B030041 0xCB030041 0xEB03005F 0x8A030041 0xAA030041 0xAA1C03FD 0x9B037C41 0x9AC30C41
    0x9B039041 0x9AC32041 0x9AC32841 0xD343FC41 0xD37DF041 0x9343FC41 0xD3400B89 0xD1019041
    0xF1001C7F 0xF97FFC41 0xF9000441 0xF8500041 0xF80FF041 0xF81F8F9E 0xF840879D 0xF81F854B
    0x39401441 0x385FD041 0x381FD041 0xB4000049 0xD63F0120 0xD61F0120 0xD65F03C0 0x9A8AB120
    0xF94003E0 0x910023E1)
  0)

(def there (label))
(def compared
  (linked (list there
                (branch-if-zero 9 there)
                (branch-if-not-zero 9 there)
                (call there))))
(is-word "cbz" (word-at compared 0) 0xB4000009)
(is-word "cbnz" (word-at compared 1) 0xB5FFFFE9)
(is-word "bl" (word-at compared 2) 0x97FFFFFE)

(print "done\n")
