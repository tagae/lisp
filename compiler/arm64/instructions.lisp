; The instructions of ARM64, as values. The function of an instruction gives its word, or a
; reference to a label, and changes nothing. The assembler (../assembler.lisp) lays them out and
; links them, and the code generator is made of them. Besides the instructions, this file says what
; a reference to a label is for ARM64, and which machine an ELF file is for.
;
; A register is its number, from 0 to 31. Number 31 is the zero register in the operations between
; registers, and the stack pointer as the base of a load or a store and in an addition or a
; subtraction of an immediate.

; Constants. `halfword` says which 16 bits of the register, from 0 to 3.
(def move-wide
  (fn (opcode register immediate halfword)
    (+ (+ opcode (shift-left (field halfword 2) 21))
       (+ (shift-left (field immediate 16) 5) register))))
; Sets the register to the immediate, shifted into its halfword, and the rest to zero.
;   movz x<register>, #<immediate>, lsl #<16 * halfword>
(def movz
  (fn (register immediate halfword) (move-wide 0xD2800000 register immediate halfword)))
; Sets one halfword of the register, and keeps the rest.
;   movk x<register>, #<immediate>, lsl #<16 * halfword>
(def movk
  (fn (register immediate halfword) (move-wide 0xF2800000 register immediate halfword)))

; Between registers: target = left op right.
(def registers
  (fn (opcode target left right)
    (+ (+ opcode (shift-left right 16)) (+ (shift-left left 5) target))))
;   add x<target>, x<left>, x<right>
(def add (fn (target left right) (registers 0x8B000000 target left right)))
;   sub x<target>, x<left>, x<right>
(def subtract (fn (target left right) (registers 0xCB000000 target left right)))
; Sets the flags from left - right, and keeps no result.
;   cmp x<left>, x<right>
(def compare (fn (left right) (registers 0xEB000000 31 left right)))
;   and x<target>, x<left>, x<right>
(def bitwise-and (fn (target left right) (registers 0x8A000000 target left right)))
;   orr x<target>, x<left>, x<right>
(def bitwise-or (fn (target left right) (registers 0xAA000000 target left right)))
;   mov x<target>, x<source>
(def move (fn (target source) (bitwise-or target 31 source)))
;   mul x<target>, x<left>, x<right>
(def multiply (fn (target left right) (registers 0x9B007C00 target left right)))
;   sdiv x<target>, x<left>, x<right>
(def divide (fn (target left right) (registers 0x9AC00C00 target left right)))
;   lsl x<target>, x<source>, x<count>
(def shift-left-register
  (fn (target source count) (registers 0x9AC02000 target source count)))
; Keeps the sign.
;   asr x<target>, x<source>, x<count>
(def shift-right-register
  (fn (target source count) (registers 0x9AC02800 target source count)))

; target = left if the condition holds, and else right.
;   csel x<target>, x<left>, x<right>, <condition>
(def select
  (fn (target left right condition)
    (registers (+ 0x9A800000 (shift-left (field condition 4) 12)) target left right)))

; Shifts by a constant, and the extraction of bits, which are all moves of a field of bits.
(def bit-field
  (fn (opcode target source rotate last)
    (+ (+ opcode (+ (shift-left (field rotate 6) 16) (shift-left (field last 6) 10)))
       (+ (shift-left source 5) target))))
;   lsl x<target>, x<source>, #<count>
(def shift-left-immediate
  (fn (target source count)
    (bit-field 0xD3400000 target source (bit-and (- 64 count) 63) (- 63 count))))
;   lsr x<target>, x<source>, #<count>
(def shift-right-immediate
  (fn (target source count) (bit-field 0xD3400000 target source count 63)))
; Keeps the sign.
;   asr x<target>, x<source>, #<count>
(def shift-right-signed-immediate
  (fn (target source count) (bit-field 0x93400000 target source count 63)))
; The low `width` bits of the source.
;   ubfx x<target>, x<source>, #0, #<width>
(def low-bits
  (fn (target source width) (bit-field 0xD3400000 target source 0 (- width 1))))

(def with-immediate
  (fn (opcode target source immediate)
    (+ (+ opcode (shift-left (field immediate 12) 10))
       (+ (shift-left source 5) target))))
;   add x<target>, x<source>, #<immediate>
(def add-immediate
  (fn (target source immediate) (with-immediate 0x91000000 target source immediate)))
;   sub x<target>, x<source>, #<immediate>
(def subtract-immediate
  (fn (target source immediate) (with-immediate 0xD1000000 target source immediate)))
; Sets the flags from the register minus the immediate, and keeps no result.
;   cmp x<register>, #<immediate>
(def compare-immediate
  (fn (register immediate) (with-immediate 0xF1000000 31 register immediate)))
; Subtracts and sets the flags.
;   subs x<target>, x<source>, #<immediate>
(def subtract-immediate-flags
  (fn (target source immediate) (with-immediate 0xF1000000 target source immediate)))

; Loads and stores, at the address in `base` plus an offset in bytes.

; With a signed offset of 9 bits. `mode` is 0 for the plain form, 1 to add the offset to the base
; afterwards and 3 to add it before.
(def unscaled
  (fn (opcode register base offset mode)
    (+ (+ opcode (+ (shift-left (signed-field offset 9) 12) (shift-left mode 10)))
       (+ (shift-left base 5) register))))

; A word: an offset from -256 to 255, or a multiple of 8 up to 32760.
(def word-access
  (fn (scaled unscaled-opcode register base offset)
    (if (and (>= offset 0) (identical? (bit-and offset 7) 0))
        (with-immediate scaled register base (quotient offset 8))
        (unscaled unscaled-opcode register base offset 0))))
;   ldr x<register>, [x<base>, #<offset>]     (ldur if the offset is negative or not a multiple of 8)
(def load
  (fn (register base offset) (word-access 0xF9400000 0xF8400000 register base offset)))
;   str x<register>, [x<base>, #<offset>]     (stur if the offset is negative or not a multiple of 8)
(def store
  (fn (register base offset) (word-access 0xF9000000 0xF8000000 register base offset)))
; Stores and then or before moves the base: the pushes and pops of a stack.
;   str x<register>, [x<base>, #<offset>]!
(def store-moving-first
  (fn (register base offset) (unscaled 0xF8000000 register base offset 3)))
;   ldr x<register>, [x<base>], #<offset>
(def load-moving-after
  (fn (register base offset) (unscaled 0xF8400000 register base offset 1)))
;   str x<register>, [x<base>], #<offset>
(def store-moving-after
  (fn (register base offset) (unscaled 0xF8000000 register base offset 1)))

; A byte: an offset from -256 to 4095.
(def byte-access
  (fn (scaled unscaled-opcode register base offset)
    (if (>= offset 0)
        (with-immediate scaled register base offset)
        (unscaled unscaled-opcode register base offset 0))))
; Loads a byte and clears the rest of the register.
;   ldrb w<register>, [x<base>, #<offset>]    (ldurb if the offset is negative)
(def load-8
  (fn (register base offset) (byte-access 0x39400000 0x38400000 register base offset)))
; Stores the low byte of the register.
;   strb w<register>, [x<base>, #<offset>]    (sturb if the offset is negative)
(def store-8
  (fn (register base offset) (byte-access 0x39000000 0x38000000 register base offset)))

;   svc #<immediate>
(def supervisor-call (fn (immediate) (+ 0xD4000001 (shift-left (field immediate 16) 5))))

; Branches and calls.

;   b <label>
(def branch (fn (label) (reference 'branch label 0x14000000)))
;   bl <label>
(def call (fn (label) (reference 'branch label 0x94000000)))
;   br x<register>
(def jump-register (fn (register) (+ 0xD61F0000 (shift-left register 5))))
;   blr x<register>
(def call-register (fn (register) (+ 0xD63F0000 (shift-left register 5))))
;   ret
(def return (fn () 0xD65F03C0))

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
;   b.<condition> <label>
(def branch-if
  (fn (condition label)
    (reference 'conditional-branch label (+ 0x54000000 (field condition 4)))))
;   cbz x<register>, <label>
(def branch-if-zero
  (fn (register label) (reference 'conditional-branch label (+ 0xB4000000 register))))
;   cbnz x<register>, <label>
(def branch-if-not-zero
  (fn (register label) (reference 'conditional-branch label (+ 0xB5000000 register))))
; Over the next instruction: what is far away is reached by an unconditional branch after these.
;   b.<condition> .+8
(def skip-if (fn (condition) (+ 0x54000040 (field condition 4))))
;   cbz x<register>, .+8
(def skip-if-zero (fn (register) (+ 0xB4000040 register)))
;   cbnz x<register>, .+8
(def skip-if-not-zero (fn (register) (+ 0xB5000040 register)))

; Puts the address of the label in the register: the page it is on (`adrp`), then its place there.
(def address
  (fn (register label)
    (list (reference 'page label (+ 0x90000000 register))
          (reference 'page-offset label (+ 0x91000000 (+ (shift-left register 5) register))))))

; Linking. What to add to the instruction at address `at` for a reference of this kind to refer to
; `target`.
(def reference-bits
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

; The machine of an ELF file: arm64.
(def elf-machine 183)
