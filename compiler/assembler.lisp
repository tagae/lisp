; The assembler: ARM64 instructions into a buffer of code, with labels for what is not known yet,
; and the writing of numbers as bytes, which the file writers use too.
;
; An assembly holds the code, the data and the fixups. A label is a place in the code or in the
; data. An instruction that refers to a label is emitted with that field zero, and `link!` fills it
; in once the addresses of code and data are known. Code reaches data relative to its own address,
; so it runs wherever it is loaded, as long as the data keeps its distance from it.
;
; An instruction is 4 bytes, so it fits a fixnum. No full 64-bit word is ever formed as one.

; A fault of the compiler, not of the program that it compiles.
(def panic
  (fn (message)
    (do (print-error "internal error: ")
        (print-error message)
        (print-error "\n")
        (exit 70))))

; Numbers as bytes, least significant first.

(def emit-16!
  (fn (buffer n)
    (do (buffer-push! buffer (bit-and n 255))
        (buffer-push! buffer (bit-and (shift-right n 8) 255)))))
(def emit-32!
  (fn (buffer n)
    (do (emit-16! buffer n)
        (emit-16! buffer (shift-right n 16)))))
(def emit-64!
  (fn (buffer n)
    (do (emit-32! buffer n)
        (emit-32! buffer (shift-right n 32)))))

(def emit-zeros!
  (fn (buffer count)
    (if (< 0 count)
        (do (buffer-push! buffer 0)
            (emit-zeros! buffer (- count 1))))))

(def align-up (fn (n alignment) (* (quotient (+ n (- alignment 1)) alignment) alignment)))
(def align!
  (fn (buffer alignment)
    (emit-zeros! buffer (- (align-up (buffer-length buffer) alignment) (buffer-length buffer)))))

(def read-32
  (fn (buffer at)
    (bit-or (bit-or (buffer-get buffer at)
                    (shift-left (buffer-get buffer (+ at 1)) 8))
            (bit-or (shift-left (buffer-get buffer (+ at 2)) 16)
                    (shift-left (buffer-get buffer (+ at 3)) 24)))))
(def patch-32!
  (fn (buffer at n)
    (do (buffer-set! buffer at (bit-and n 255))
        (buffer-set! buffer (+ at 1) (bit-and (shift-right n 8) 255))
        (buffer-set! buffer (+ at 2) (bit-and (shift-right n 16) 255))
        (buffer-set! buffer (+ at 3) (bit-and (shift-right n 24) 255)))))

; Assemblies and labels.

; A vector of the code, the data and the fixups.
(def assembly
  (fn ()
    (let ((new (vector 3)))
      (do (vector-set! new 0 (buffer))
          (vector-set! new 1 (buffer))
          new))))
(def assembly-code (fn (assembly) (vector-get assembly 0)))
(def assembly-data (fn (assembly) (vector-get assembly 1)))

; A vector of `code` or `data`, and the offset there. Both are `nil` until the label is placed.
(def label (fn () (vector 2)))

(def place-in!
  (fn (label section offset)
    (do (if (vector-get label 0) (panic "a label is placed twice"))
        (vector-set! label 0 section)
        (vector-set! label 1 offset))))
; At the next instruction, or at the next byte of data.
(def place!
  (fn (assembly label) (place-in! label 'code (buffer-length (assembly-code assembly)))))
(def place-data!
  (fn (assembly label) (place-in! label 'data (buffer-length (assembly-data assembly)))))

; Instructions. A register is its number, from 0 to 31.

(def instruction!
  (fn (assembly word) (emit-32! (assembly-code assembly) word)))

; A fixup is a vector of its kind, the offset of the instruction and the label.
(def instruction-to!
  (fn (assembly kind label word)
    (let ((fixup (vector 3)))
      (do (vector-set! fixup 0 kind)
          (vector-set! fixup 1 (buffer-length (assembly-code assembly)))
          (vector-set! fixup 2 label)
          (vector-set! assembly 2 (pair fixup (vector-get assembly 2)))
          (instruction! assembly word)))))

; The operand, which must fit in an unsigned field of so many bits.
(def field
  (fn (n bits)
    (if (and (>= n 0) (< n (shift-left 1 bits)))
        n
        (panic "an operand does not fit its instruction"))))

; `halfword` says which 16 bits of the register, from 0 to 3.
(def move-wide!
  (fn (assembly opcode register immediate halfword)
    (instruction! assembly
                  (+ (+ opcode (shift-left (field halfword 2) 21))
                     (+ (shift-left (field immediate 16) 5) register)))))
; Sets the register to the immediate, shifted into its halfword, and the rest to zero.
(def movz!
  (fn (assembly register immediate halfword)
    (move-wide! assembly 0xD2800000 register immediate halfword)))
; Sets one halfword of the register, and keeps the rest.
(def movk!
  (fn (assembly register immediate halfword)
    (move-wide! assembly 0xF2800000 register immediate halfword)))

(def with-immediate!
  (fn (assembly opcode target source immediate)
    (instruction! assembly
                  (+ (+ opcode (shift-left (field immediate 12) 10))
                     (+ (shift-left source 5) target)))))
(def add-immediate!
  (fn (assembly target source immediate)
    (with-immediate! assembly 0x91000000 target source immediate)))
; Subtracts and sets the flags.
(def subtract-immediate!
  (fn (assembly target source immediate)
    (with-immediate! assembly 0xF1000000 target source immediate)))
; Stores the low byte of `register` at the address in `base` plus `offset`.
(def store-byte!
  (fn (assembly register base offset)
    (with-immediate! assembly 0x39000000 register base offset)))

(def supervisor-call!
  (fn (assembly immediate)
    (instruction! assembly (+ 0xD4000001 (shift-left (field immediate 16) 5)))))

(def branch!
  (fn (assembly label) (instruction-to! assembly 'branch label 0x14000000)))

(def condition-equal 0)
(def condition-not-equal 1)
(def branch-if!
  (fn (assembly condition label)
    (instruction-to! assembly 'conditional-branch label (+ 0x54000000 (field condition 4)))))

; Puts the address of the label in the register: the page it is on (`adrp`), then its place there.
(def address!
  (fn (assembly register label)
    (do (instruction-to! assembly 'page label (+ 0x90000000 register))
        (instruction-to! assembly 'page-offset label
                         (+ 0x91000000 (+ (shift-left register 5) register))))))

; Linking.

; The signed number in a field of so many bits, which it must fit.
(def signed-field
  (fn (n bits)
    (let ((half (shift-left 1 (- bits 1))))
      (if (and (>= n (- 0 half)) (< n half))
          (bit-and n (- (shift-left 1 bits) 1))
          (panic "a label is out of reach")))))

(def label-address
  (fn (label code-address data-address)
    (cond ((identical? (vector-get label 0) 'code) (+ code-address (vector-get label 1)))
          ((identical? (vector-get label 0) 'data) (+ data-address (vector-get label 1)))
          (t (panic "a label is not placed")))))

; What to add to the instruction at address `at` for it to refer to `target`.
(def reference
  (fn (kind at target)
    (cond ((identical? kind 'branch)
           (signed-field (shift-right (- target at) 2) 26))
          ((identical? kind 'conditional-branch)
           (shift-left (signed-field (shift-right (- target at) 2) 19) 5))
          ((identical? kind 'page)
           (let ((pages (signed-field (- (shift-right target 12) (shift-right at 12)) 21)))
             (+ (shift-left (bit-and pages 3) 29)
                (shift-left (shift-right pages 2) 5))))
          (t (shift-left (bit-and target 0xFFF) 10)))))

(def link-fixups!
  (fn (code fixups code-address data-address)
    (if fixups
        (let ((kind (vector-get (first fixups) 0))
              (offset (vector-get (first fixups) 1))
              (target (label-address (vector-get (first fixups) 2) code-address data-address)))
          (do (patch-32! code offset
                         (+ (read-32 code offset) (reference kind (+ code-address offset) target)))
              (link-fixups! code (rest fixups) code-address data-address))))))

; Fills in the references, for code and data loaded at these addresses. To be done once.
(def link!
  (fn (assembly code-address data-address)
    (link-fixups! (assembly-code assembly) (vector-get assembly 2) code-address data-address)))
