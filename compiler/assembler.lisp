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

; Instructions. A register is its number, from 0 to 31. Number 31 is the zero register in the
; operations between registers, and the stack pointer as the base of a load or a store and in an
; addition or a subtraction of an immediate.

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

; The signed number in a field of so many bits, which it must fit.
(def signed-field
  (fn (n bits)
    (let ((half (shift-left 1 (- bits 1))))
      (if (and (>= n (- 0 half)) (< n half))
          (bit-and n (- (shift-left 1 bits) 1))
          (panic "an operand is out of reach")))))

; Constants. `halfword` says which 16 bits of the register, from 0 to 3.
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

; Between registers: target = left op right.
(def registers!
  (fn (assembly opcode target left right)
    (instruction! assembly
                  (+ (+ opcode (shift-left right 16)) (+ (shift-left left 5) target)))))
(def add! (fn (assembly target left right) (registers! assembly 0x8B000000 target left right)))
(def subtract! (fn (assembly target left right) (registers! assembly 0xCB000000 target left right)))
; Sets the flags from left - right, and keeps no result.
(def compare! (fn (assembly left right) (registers! assembly 0xEB000000 31 left right)))
(def and! (fn (assembly target left right) (registers! assembly 0x8A000000 target left right)))
(def or! (fn (assembly target left right) (registers! assembly 0xAA000000 target left right)))
(def move! (fn (assembly target source) (or! assembly target 31 source)))
(def multiply! (fn (assembly target left right) (registers! assembly 0x9B007C00 target left right)))
(def divide! (fn (assembly target left right) (registers! assembly 0x9AC00C00 target left right)))
; target = from - left * right
(def multiply-subtract!
  (fn (assembly target left right from)
    (registers! assembly (+ 0x9B008000 (shift-left from 10)) target left right)))
(def shift-left-register!
  (fn (assembly target source count) (registers! assembly 0x9AC02000 target source count)))
; Keeps the sign.
(def shift-right-register!
  (fn (assembly target source count) (registers! assembly 0x9AC02800 target source count)))

; target = left if the condition holds, and else right.
(def select!
  (fn (assembly target left right condition)
    (registers! assembly (+ 0x9A800000 (shift-left (field condition 4) 12)) target left right)))

; Shifts by a constant, and the extraction of bits, which are all moves of a field of bits.
(def bit-field!
  (fn (assembly opcode target source rotate last)
    (instruction! assembly
                  (+ (+ opcode (+ (shift-left (field rotate 6) 16) (shift-left (field last 6) 10)))
                     (+ (shift-left source 5) target)))))
(def shift-left!
  (fn (assembly target source count)
    (bit-field! assembly 0xD3400000 target source (remainder (- 64 count) 64) (- 63 count))))
(def shift-right!
  (fn (assembly target source count) (bit-field! assembly 0xD3400000 target source count 63)))
; Keeps the sign.
(def shift-right-signed!
  (fn (assembly target source count) (bit-field! assembly 0x93400000 target source count 63)))
; The low `width` bits of the source.
(def low-bits!
  (fn (assembly target source width)
    (bit-field! assembly 0xD3400000 target source 0 (- width 1))))

(def with-immediate!
  (fn (assembly opcode target source immediate)
    (instruction! assembly
                  (+ (+ opcode (shift-left (field immediate 12) 10))
                     (+ (shift-left source 5) target)))))
(def add-immediate!
  (fn (assembly target source immediate)
    (with-immediate! assembly 0x91000000 target source immediate)))
(def subtract-immediate!
  (fn (assembly target source immediate)
    (with-immediate! assembly 0xD1000000 target source immediate)))
; Sets the flags from the register minus the immediate, and keeps no result.
(def compare-immediate!
  (fn (assembly register immediate) (with-immediate! assembly 0xF1000000 31 register immediate)))
; Subtracts and sets the flags.
(def subtract-immediate-flags!
  (fn (assembly target source immediate)
    (with-immediate! assembly 0xF1000000 target source immediate)))

; Loads and stores, at the address in `base` plus an offset in bytes.

; With a signed offset of 9 bits. `mode` is 0 for the plain form, 1 to add the offset to the base
; afterwards and 3 to add it before.
(def unscaled!
  (fn (assembly opcode register base offset mode)
    (instruction! assembly
                  (+ (+ opcode (+ (shift-left (signed-field offset 9) 12) (shift-left mode 10)))
                     (+ (shift-left base 5) register)))))

; A word: an offset from -256 to 255, or a multiple of 8 up to 32760.
(def word-access!
  (fn (assembly scaled unscaled register base offset)
    (if (and (>= offset 0) (identical? (remainder offset 8) 0))
        (with-immediate! assembly scaled register base (quotient offset 8))
        (unscaled! assembly unscaled register base offset 0))))
(def load!
  (fn (assembly register base offset)
    (word-access! assembly 0xF9400000 0xF8400000 register base offset)))
(def store!
  (fn (assembly register base offset)
    (word-access! assembly 0xF9000000 0xF8000000 register base offset)))
; Stores and then or before moves the base: the pushes and pops of a stack.
(def store-moving-first!
  (fn (assembly register base offset) (unscaled! assembly 0xF8000000 register base offset 3)))
(def load-moving-after!
  (fn (assembly register base offset) (unscaled! assembly 0xF8400000 register base offset 1)))
(def store-moving-after!
  (fn (assembly register base offset) (unscaled! assembly 0xF8000000 register base offset 1)))

; A byte: an offset from -256 to 4095.
(def byte-access!
  (fn (assembly scaled unscaled register base offset)
    (if (>= offset 0)
        (with-immediate! assembly scaled register base offset)
        (unscaled! assembly unscaled register base offset 0))))
; Loads a byte and clears the rest of the register.
(def load-byte!
  (fn (assembly register base offset)
    (byte-access! assembly 0x39400000 0x38400000 register base offset)))
; Stores the low byte of the register.
(def store-byte!
  (fn (assembly register base offset)
    (byte-access! assembly 0x39000000 0x38000000 register base offset)))

(def supervisor-call!
  (fn (assembly immediate)
    (instruction! assembly (+ 0xD4000001 (shift-left (field immediate 16) 5)))))

; Branches and calls.

(def branch!
  (fn (assembly label) (instruction-to! assembly 'branch label 0x14000000)))
(def call!
  (fn (assembly label) (instruction-to! assembly 'branch label 0x94000000)))
(def jump-register!
  (fn (assembly register) (instruction! assembly (+ 0xD61F0000 (shift-left register 5)))))
(def call-register!
  (fn (assembly register) (instruction! assembly (+ 0xD63F0000 (shift-left register 5)))))
(def return! (fn (assembly) (instruction! assembly 0xD65F03C0)))

; Conditions on the flags. `unsigned-` ones compare as unsigned numbers.
(def condition-equal 0)
(def condition-not-equal 1)
(def condition-unsigned-at-least 2)
(def condition-unsigned-below 3)
(def condition-unsigned-above 8)
(def condition-unsigned-at-most 9)
(def condition-at-least 10)
(def condition-below 11)
(def condition-above 12)
(def condition-at-most 13)

; Conditional branches reach 1 MB, so they go to labels of the same function only.
(def branch-if!
  (fn (assembly condition label)
    (instruction-to! assembly 'conditional-branch label (+ 0x54000000 (field condition 4)))))
(def branch-if-zero!
  (fn (assembly register label)
    (instruction-to! assembly 'conditional-branch label (+ 0xB4000000 register))))
(def branch-if-not-zero!
  (fn (assembly register label)
    (instruction-to! assembly 'conditional-branch label (+ 0xB5000000 register))))
; Over the next instruction: what is far away is reached by an unconditional branch after these.
(def skip-if!
  (fn (assembly condition) (instruction! assembly (+ 0x54000040 (field condition 4)))))
(def skip-if-zero!
  (fn (assembly register) (instruction! assembly (+ 0xB4000040 register))))
(def skip-if-not-zero!
  (fn (assembly register) (instruction! assembly (+ 0xB5000040 register))))

; Puts the address of the label in the register: the page it is on (`adrp`), then its place there.
(def address!
  (fn (assembly register label)
    (do (instruction-to! assembly 'page label (+ 0x90000000 register))
        (instruction-to! assembly 'page-offset label
                         (+ 0x91000000 (+ (shift-left register 5) register))))))

; Linking.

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
