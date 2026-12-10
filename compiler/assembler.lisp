; The assembler: ARM64 instructions as values, the assembling of them into bytes, with labels for
; what is not known yet, and bytes as values, which the file writers use too.
;
; Code is a fragment, which is one of:
;
; - `nil`, which is no code
; - an instruction, as its word: 4 bytes, so it fits a fixnum
; - a list of fragments, which follow each other
; - a label, which marks the place of what follows it
; - a reference: an instruction that refers to a label, `(kind label word)`, where the word has the
;   field for the label zero
; - data, `(data label alignment bytes)`, which goes to the data wherever it is in the code
;
; The function of an instruction gives its fragment and changes nothing, so code is put together
; with `list`. `assemble` lays the code and the data out, and `link` fills in the references once
; their addresses are known. Code reaches data relative to its own address, so it runs wherever it
; is loaded, as long as the data keeps its distance from it.
;
; No full 64-bit word is ever formed as one fixnum.

; A fault of the compiler, not of the program that it compiles.
(def panic
  (fn (message)
    (do (print-error "internal error: ")
        (print-error message)
        (print-error "\n")
        (exit 70))))

; Bytes as values. A binary is `nil`, which is nothing, a byte, a bytevector, or a list of
; binaries, which follow each other.

(def add-binary!
  (fn (buffer binary)
    (cond ((not binary) nil)
          ((integer? binary) (buffer-push! buffer binary))
          ((pair? binary)
           (do (add-binary! buffer (first binary))
               (add-binary! buffer (rest binary))))
          (t (buffer-add-bytes! buffer binary)))))

(def binary->bytes
  (fn (binary)
    (let ((all (buffer)))
      (do (add-binary! all binary)
          (buffer->bytes all)))))

; The bytevector, followed by zeros up to `length` bytes.
(def padded
  (fn (content length) (list content (bytes (- length (bytes-length content))))))

; Numbers, least significant byte first.
(def little-16 (fn (n) (list (bit-and n 255) (bit-and (shift-right n 8) 255))))
(def little-32 (fn (n) (list (little-16 n) (little-16 (shift-right n 16)))))
(def little-64 (fn (n) (list (little-32 n) (little-32 (shift-right n 32)))))

(def align-up (fn (n alignment) (* (quotient (+ n (- alignment 1)) alignment) alignment)))

; The 32-bit number at `at` in a bytevector.
(def read-32
  (fn (bytes at)
    (bit-or (bit-or (bytes-get bytes at)
                    (shift-left (bytes-get bytes (+ at 1)) 8))
            (bit-or (shift-left (bytes-get bytes (+ at 2)) 16)
                    (shift-left (bytes-get bytes (+ at 3)) 24)))))
(def patch-32!
  (fn (bytes at n)
    (do (bytes-set! bytes at (bit-and n 255))
        (bytes-set! bytes (+ at 1) (bit-and (shift-right n 8) 255))
        (bytes-set! bytes (+ at 2) (bit-and (shift-right n 16) 255))
        (bytes-set! bytes (+ at 3) (bit-and (shift-right n 24) 255)))))

; Labels and data.

; A vector of `code` or `data`, and the offset there. Both are `nil` until the code that holds the
; label is assembled, which places it once and for all.
(def label (fn () (vector 2)))

(def data (fn (label alignment bytes) (list 'data label alignment bytes)))

; A word of data that holds `n`.
(def data-word
  (fn (label n) (data label 8 (binary->bytes (little-64 n)))))

; Instructions. A register is its number, from 0 to 31. Number 31 is the zero register in the
; operations between registers, and the stack pointer as the base of a load or a store and in an
; addition or a subtraction of an immediate.

(def reference (fn (kind label word) (list kind label word)))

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
; target = from - left * right
;   msub x<target>, x<left>, x<right>, x<from>
(def multiply-subtract
  (fn (target left right from)
    (registers (+ 0x9B008000 (shift-left from 10)) target left right)))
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
    (bit-field 0xD3400000 target source (remainder (- 64 count) 64) (- 63 count))))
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
    (if (and (>= offset 0) (identical? (remainder offset 8) 0))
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

; Assembling.

(def place!
  (fn (label section offset)
    (do (if (vector-get label 0) (panic "a label is placed twice"))
        (vector-set! label 0 section)
        (vector-set! label 1 offset))))

(def lay-out-data!
  (fn (label alignment content data)
    (let ((end (buffer-length data)))
      (do (buffer-add-bytes! data (bytes (- (align-up end alignment) end)))
          (place! label 'data (buffer-length data))
          (buffer-add-bytes! data content)))))

; Appends an instruction to the code. There are too many to make a binary of each.
(def emit-32!
  (fn (code word)
    (do (buffer-push! code (bit-and word 255))
        (buffer-push! code (bit-and (shift-right word 8) 255))
        (buffer-push! code (bit-and (shift-right word 16) 255))
        (buffer-push! code (bit-and (shift-right word 24) 255)))))

; Lays out a fragment at the end of the code and of the data, and gives the references that it
; holds, each with its offset in the code, in front of those in `references`.
(def lay-out
  (fn (fragment code data references)
    (cond ((not fragment) references)
          ((integer? fragment) (do (emit-32! code fragment) references))
          ((not (pair? fragment))
           (do (place! fragment 'code (buffer-length code))
               references))
          ((identical? (first fragment) 'data)
           (do (lay-out-data! (second fragment) (third fragment) (third (rest fragment)) data)
               references))
          ((symbol? (first fragment))
           (let ((offset (buffer-length code)))
             (do (emit-32! code (third fragment))
                 (pair (pair offset fragment) references))))
          (t (lay-out-all fragment code data references)))))
(def lay-out-all
  (fn (fragments code data references)
    (if fragments
        (lay-out-all (rest fragments) code data (lay-out (first fragments) code data references))
        references)))

; The assembly of a fragment: its code and its data, as bytevectors, and the references in the code.
; It places the labels of the fragment, which can therefore be assembled only once.
(def assemble
  (fn (fragment)
    (let ((code (buffer))
          (data (buffer)))
      (let ((references (lay-out fragment code data nil)))
        (list (buffer->bytes code) (buffer->bytes data) references)))))
(def assembly-code (fn (assembly) (first assembly)))
(def assembly-data (fn (assembly) (second assembly)))

; Linking.

(def label-address
  (fn (label code-address data-address)
    (cond ((identical? (vector-get label 0) 'code) (+ code-address (vector-get label 1)))
          ((identical? (vector-get label 0) 'data) (+ data-address (vector-get label 1)))
          (t (panic "a label is not placed")))))

; What to add to the instruction at address `at` for it to refer to `target`.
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

; Each reference is its offset, its kind, its label and its word.
(def link-references!
  (fn (code references code-address data-address)
    (if references
        (let ((offset (first (first references)))
              (kind (second (first references)))
              (target (label-address (third (first references)) code-address data-address)))
          (do (patch-32! code
                         offset
                         (+ (read-32 code offset)
                            (reference-bits kind (+ code-address offset) target)))
              (link-references! code (rest references) code-address data-address))))))

; The code of the assembly, with its references filled in, for code and data loaded at these
; addresses.
(def link
  (fn (assembly code-address data-address)
    (let ((code (bytes (bytes-length (assembly-code assembly)))))
      (do (bytes-copy! (assembly-code assembly) code 0 (bytes-length code))
          (link-references! code (third assembly) code-address data-address)
          code))))
