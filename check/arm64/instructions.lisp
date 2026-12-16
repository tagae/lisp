; Checks the instructions of ARM64 (compiler/arm64/instructions.lisp), loaded after the prelude, the
; assembler and the checks of the assembler (check/assembler.lisp). The words that are expected are
; those that another assembler makes. A check that fails writes its name, and the program ends with
; `done`.

; Instructions without labels.
(def word-checks
  (list (is-word "movz" (movz 0 1 0) 0xD2800020)
        (is-word "movz-x16" (movz 16 4 0) 0xD2800090)
        (is-word "movz-shifted" (movz 3 0xFFFF 3) 0xD2FFFFE3)
        (is-word "movk" (movk 5 0x1234 1) 0xF2A24685)
        (is-word "add" (add-immediate 1 2 4095) 0x913FFC41)
        (is-word "subs" (subtract-immediate-flags 19 19 1) 0xF1000673)
        (is-word "strb" (store-8 3 1 0) 0x39000023)
        (is-word "strb-offset" (store-8 30 29 4095) 0x393FFFBE)
        (is-word "svc" (supervisor-call 0x80) 0xD4001001)))

; The code of linked code, at 0x100004000 with the data at 0x100008000.
(def linked (fn [code] (link (assemble 'macos (list code)) 0x100004000 0x100008000)))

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
(def branch-checks
  (list (is-word "b-forward" (word-at branches 0) 0x14000002)
        (is-word "b-backward" (word-at branches 1) 0x17FFFFFF)
        (is-word "b.ne" (word-at branches 2) 0x54FFFFC1)
        (is-word "b.eq" (word-at branches 3) 0x54000020)))

; Addresses: `adrp` and `add`, with the page ahead, behind, and the same.
(def reach
  (fn [data-offset code-address data-address]
    (let [target (label)]
      (link (assemble 'macos
                      (list (list (data (label) 1 (zeros data-offset))
                                  (data target 1 (bytes nil))
                                  (address 1 target))))
            code-address
            data-address))))
(def forward (reach 0x10 0x100000FF8 0x100004000))
(def backward (reach 0xFFC 0x100008000 0x100004000))
(def next-page (reach 0 0x100000000 0x100001000))
(def same-page (reach 8 0x100000000 0x100000000))
(def address-checks
  (list (is-word "adrp-forward" (word-at forward 0) 0x90000021)
        (is-word "add-forward" (word-at forward 1) 0x91004021)
        (is-word "adrp-backward" (word-at backward 0) 0x90FFFFE1)
        (is-word "add-backward" (word-at backward 1) 0x913FF021)
        (is-word "adrp-one-page" (word-at next-page 0) 0xB0000001)
        (is-word "adrp-same-page" (word-at same-page 0) 0x90000001)
        (is-word "add-same-page" (word-at same-page 1) 0x91002021)))

; Between registers, shifts, loads and stores, and the rest.
(def compare-words
  (fn [words expected index]
    (if words
        (pair (is-word (string-append "word-" (integer->string index))
                       (first words)
                       (first expected))
              (compare-words (rest words) (rest expected) (+ index 1))))))
(def instruction-checks
  (compare-words
    (list (add 1 2 3)
          (subtract 1 2 3)
          (compare 2 3)
          (bitwise-and 1 2 3)
          (bitwise-or 1 2 3)
          (move 29 28)
          (multiply 1 2 3)
          (divide 1 2 3)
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
      0x9AC32041 0x9AC32841 0xD343FC41 0xD37DF041 0x9343FC41 0xD3400B89 0xD1019041 0xF1001C7F
      0xF97FFC41 0xF9000441 0xF8500041 0xF80FF041 0xF81F8F9E 0xF840879D 0xF81F854B 0x39401441
      0x385FD041 0x381FD041 0xB4000049 0xD63F0120 0xD61F0120 0xD65F03C0 0x9A8AB120 0xF94003E0
      0x910023E1)
    0))

; A name that another form places, and a global that none does, which has the slot for those.
(def across
  (link (assemble 'macos
                  (list (list (call "a routine") (address 1 'defined) (address 2 'undefined))
                        (list (data unbound-slot 8 (zeros 8)) (data 'defined 8 (zeros 8)))
                        (list "a routine" (return))))
        0
        0x1000))
(def name-checks
  (list (is-word "bl-to-a-name" (word-at across 0) 0x94000005)
        (is-word "add-defined" (word-at across 2) 0x91002021)
        (is-word "add-undefined" (word-at across 4) 0x91000042)))

; The rest of what refers to a label.
(def there (label))
(def compared
  (linked (list there
                (branch-if-zero 9 there)
                (branch-if-not-zero 9 there)
                (call there))))
(def call-checks
  (list (is-word "cbz" (word-at compared 0) 0xB4000009)
        (is-word "cbnz" (word-at compared 1) 0xB5FFFFE9)
        (is-word "bl" (word-at compared 2) 0x97FFFFFE)))

(def main
  (fn [kernel arguments]
    (report kernel
            (list assembler-checks
                  instruction-checks
                  word-checks
                  branch-checks
                  address-checks
                  name-checks
                  call-checks))))
