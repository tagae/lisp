; The code of the primitives. Each finds its operands in x0, x1 and so on, the first in x0, and
; leaves its value in x0. They check their operands from left to right, the type of each before its
; range.

; `t` if the condition holds of the flags, and else `nil`. Uses x9 and x10.
(def boolean
  (fn [condition]
    (list (load-slot 9 truth-slot)
          (put-nil 10)
          (select 0 9 10 condition))))

(def check-fixnum
  (fn [register]
    (list (low-bits 9 register 3)
          (fail-unless-zero 9 33))))
(def check-fixnums
  (fn []
    (list (bitwise-or 9 0 1)
          (check-fixnum 9))))

; Pairs.

; `first` is the word 1 below the tagged pointer, `rest` the word 7 above.
(def emit-pair-field
  (fn [offset]
    (let [done (label)]
      (list (compare-immediate 0 2)
            (branch-if condition-equal done)
            (compare-tag 0 1)
            (fail-unless condition-equal 33)
            (load 0 0 offset)
            done))))

(def emit-tag-test
  (fn [tag]
    (list (compare-tag 0 tag)
          (boolean condition-equal))))

; Whether x0 is an object of this type: when it is not an object, the flags already say unequal.
(def emit-type-test
  (fn [type]
    (let [answer (label)]
      (list (compare-tag 0 3)
            (branch-if condition-not-equal answer)
            (load-8 9 0 -3)
            (compare-immediate 9 type)
            answer
            (boolean condition-equal)))))

; Arithmetic, on the tagged words: a fixnum is its value times 8.

(def emit-product
  (fn []
    (list (check-fixnums)
          (shift-right-signed-immediate 9 0 3)
          (multiply 0 9 1))))

(def check-division
  (fn []
    (list (check-fixnums)
          (fail-if-zero 1 36))))
; The quotient of the words is that of the numbers, without its tag.
(def emit-quotient
  (fn []
    (list (check-division)
          (divide 9 0 1)
          (shift-left-immediate 0 9 3))))

; Leaves the count, which is from 0 to 63, in x9.
(def check-shift
  (fn []
    (list (check-fixnums)
          (compare-immediate 1 512)
          (fail-unless condition-unsigned-below 35)
          (shift-right-signed-immediate 9 1 3))))
(def emit-shift-left
  (fn []
    (list (check-shift)
          (shift-left-register 0 0 9))))
(def emit-shift-right
  (fn []
    (list (check-shift)
          (shift-right-register 0 0 9)
          (shift-right-immediate 0 0 3)
          (shift-left-immediate 0 0 3))))

; Objects. The header is 3 below the tagged pointer, and what follows it 5 above.

; The length of the object in the register, as a fixnum.
(def load-length
  (fn [target object]
    (list (load target object -3)
          (shift-right-immediate target target 8)
          (shift-left-immediate target target 3))))

(def emit-length
  (fn [type]
    (list (check-object 0 type 33)
          (load-length 0 0))))

; x1 must be an index into the object in x0, which is of this type.
(def check-index
  (fn [type]
    (list (check-object 0 type 33)
          (check-fixnum 1)
          (load-length 10 0)
          (compare 1 10)
          (fail-unless condition-unsigned-below 34))))

; The address of the byte at the index x1 of the object in x0, less 5, into x9.
(def byte-address
  (fn []
    (list (shift-right-immediate 9 1 3)
          (add 9 0 9))))

(def emit-byte-get
  (fn [type]
    (list (check-index type)
          (byte-address)
          (load-8 9 9 5)
          (shift-left-immediate 0 9 3))))

; Allocates an object of x22 bytes, header and padding apart, and writes its header: the address of
; the object, not yet tagged, is left in x0.
(def allocate-bytes
  (fn [type]
    (list (add-immediate 0 22 15)
          (shift-right-immediate 0 0 3)
          (shift-left-immediate 0 0 3)
          (allocate)
          (shift-left-immediate 9 22 8)
          (add-immediate 9 9 type)
          (store 9 0 0))))

; Goes to `done` if x10 is `nil`, and else gives the first element of the list that it must be in
; x11, and the rest in x10. Uses x9.
(def next-element
  (fn [done]
    (list (compare-immediate 10 2)
          (branch-if condition-equal done)
          (compare-tag 10 1)
          (fail-unless condition-equal 33)
          (load 11 10 -1)
          (load 10 10 7))))

; The bytevector of the parts in a list, each a byte or a bytevector. It goes through them twice: to
; check them and add up their lengths in x22, and then to copy them.
(def emit-bytes
  (fn []
    (let [measure (label)
          measure-bytes (label)
          measured (label)
          copy (label)
          copy-bytes (label)
          copy-next (label)
          done (label)]
      (list (move 21 0)
            (move 10 0)
            (raw 22 0)
            measure
            (next-element measured)
            (low-bits 9 11 3)
            (branch-if-not-zero 9 measure-bytes)
            (compare-immediate 11 2048)
            (fail-unless condition-unsigned-below 35)
            (add-immediate 22 22 1)
            (branch measure)
            measure-bytes
            (check-object 11 3 33)
            (load 9 11 -3)
            (shift-right-immediate 9 9 8)
            (add 22 22 9)
            (branch measure)
            measured
            (allocate-bytes 3)
            (move 10 21)
            (add-immediate 12 0 8)
            copy
            (next-element done)
            (low-bits 9 11 3)
            (branch-if-not-zero 9 copy-bytes)
            (shift-right-immediate 11 11 3)
            (store-8 11 12 0)
            (add-immediate 12 12 1)
            (branch copy)
            copy-bytes
            (load 13 11 -3)
            (shift-right-immediate 13 13 8)
            copy-next
            (branch-if-zero 13 copy)
            (load-8 14 11 5)
            (store-8 14 12 0)
            (add-immediate 11 11 1)
            (add-immediate 12 12 1)
            (subtract-immediate 13 13 1)
            (branch copy-next)
            done
            (add-immediate 0 0 3)))))

; Fails if one of the x22 bytes of the bytevector in x21 is above 127.
(def check-ascii
  (fn []
    (let [again (label)
          done (label)]
      (list (add-immediate 10 21 5)
            (add 11 10 22)
            again
            (compare 10 11)
            (branch-if condition-equal done)
            (load-8 12 10 0)
            (add-immediate 10 10 1)
            (compare-immediate 12 128)
            (fail-unless condition-unsigned-below 35)
            (branch again)
            done))))

(def emit-bytes->string
  (fn []
    (let [again (label)
          done (label)]
      (list (check-object 0 3 33)
            (move 21 0)
            (load 22 0 -3)
            (shift-right-immediate 22 22 8)
            (check-ascii)
            (allocate-bytes 2)
            (add-immediate 10 21 5)
            (add-immediate 11 0 8)
            (move 12 22)
            again
            (branch-if-zero 12 done)
            (load-8 13 10 0)
            (store-8 13 11 0)
            (add-immediate 10 10 1)
            (add-immediate 11 11 1)
            (subtract-immediate 12 12 1)
            (branch again)
            done
            (add-immediate 0 0 3)))))

(def emit-symbol-name
  (fn []
    (list (check-object 0 1 33)
          (load 0 0 5))))

; The symbol of the name in x0. The runtime's `runtime-intern` gives it with a table of the symbols
; that has it, which takes the place of the one in the slot.
(def emit-symbol
  (fn []
    (list (move 21 0)
          (load-global 'runtime-intern)
          (push 0)
          (push 21)
          (load-slot 0 symbols-slot)
          (push 0)
          (call-function 2)
          (load 10 0 7)
          (store-slot 10 symbols-slot)
          (load 0 0 -1))))

; What only compiled code has. What reaches the system or the memory takes the kernel first.

(def check-kernel (fn [] (check-object 0 6 33)))

; A symbol is a header of type 1 and its name, a string in x0.
(def emit-make-symbol
  (fn []
    (list (move 21 0)
          (raw 0 16)
          (allocate)
          (movz 9 1 0)
          (store 9 0 0)
          (store 21 0 8)
          (add-immediate 0 0 3))))

; The address of the object, as a fixnum.
(def emit-address-of
  (fn []
    (list (shift-right-immediate 0 0 3)
          (shift-left-immediate 0 0 3)
          (shift-left-immediate 0 0 3))))

(def untag-into
  (fn [target source] (shift-right-signed-immediate target source 3)))

(def emit-load-byte
  (fn []
    (list (check-kernel)
          (check-fixnum 1)
          (untag-into 9 1)
          (load-8 0 9 0)
          (shift-left-immediate 0 0 3))))
(def emit-load-word
  (fn []
    (list (check-kernel)
          (check-fixnum 1)
          (untag-into 9 1)
          (load 0 9 0)
          (shift-left-immediate 0 0 3))))

; A word of the kernel that start-up put there, as a fixnum.
(def emit-kernel-field
  (fn [offset]
    (list (check-kernel)
          (load 0 0 offset)
          (shift-left-immediate 0 0 3))))

; After the kernel, the operands are the number of the system call and its six arguments, all
; fixnums. The value is what the system returns, or minus the number of its error.
(def emit-syscall
  (fn []
    (list (check-kernel)
          (map check-fixnum '(1 2 3 4 5 6 7))
          (per-system (untag-into 16 1) (untag-into 8 1))
          (untag-into 0 2)
          (untag-into 1 3)
          (untag-into 2 4)
          (untag-into 3 5)
          (untag-into 4 6)
          (untag-into 5 7)
          (trap)
          (shift-left-immediate 0 0 3))))

(def emit-primitive
  (fn [name]
    (cond ((identical? name 'pair) (list (move 21 0) (move 22 1) (make-pair)))
          ((identical? name 'first) (emit-pair-field -1))
          ((identical? name 'rest) (emit-pair-field 7))
          ((identical? name 'pair?) (emit-tag-test 1))
          ((identical? name 'integer?) (emit-tag-test 0))
          ((identical? name 'identical?) (list (compare 0 1) (boolean condition-equal)))
          ((identical? name 'symbol?) (emit-type-test 1))
          ((identical? name '+) (list (check-fixnums) (add 0 0 1)))
          ((identical? name '-) (list (check-fixnums) (subtract 0 0 1)))
          ((identical? name '*) (emit-product))
          ((identical? name 'quotient) (emit-quotient))
          ((identical? name '<) (list (check-fixnums) (compare 0 1) (boolean condition-below)))
          ((identical? name 'bit-and) (list (check-fixnums) (bitwise-and 0 0 1)))
          ((identical? name 'bit-or) (list (check-fixnums) (bitwise-or 0 0 1)))
          ((identical? name 'shift-left) (emit-shift-left))
          ((identical? name 'shift-right) (emit-shift-right))
          ((identical? name 'string-length) (emit-length 2))
          ((identical? name 'string-byte) (emit-byte-get 2))
          ((identical? name 'bytes->string) (emit-bytes->string))
          ((identical? name 'bytes) (emit-bytes))
          ((identical? name 'bytes-length) (emit-length 3))
          ((identical? name 'bytes-get) (emit-byte-get 3))
          ((identical? name 'symbol) (emit-symbol))
          ((identical? name 'symbol-name) (emit-symbol-name))
          ((identical? name 'make-symbol) (list (check-object 0 2 33) (emit-make-symbol)))
          ((identical? name 'address-of) (emit-address-of))
          ((identical? name 'load-byte) (emit-load-byte))
          ((identical? name 'load-word) (emit-load-word))
          ((identical? name 'argument-count) (emit-kernel-field 5))
          ((identical? name 'argument-vector) (emit-kernel-field 13))
          ((identical? name 'syscall) (emit-syscall))
          (t (panic "a primitive without code")))))
