; The code of the primitives. Each finds its operands in x0, x1 and so on, the first in x0, and
; leaves its value in x0. They check their operands from left to right, the type of each before its
; range.

; `t` if the condition holds of the flags, and else `nil`. Uses x9 and x10.
(def boolean!
  (fn (condition)
    (do (load-slot! 9 truth-slot)
        (nil! 10)
        (select! asm 0 9 10 condition))))

(def check-fixnum!
  (fn (register)
    (do (low-bits! asm 9 register 3)
        (fail-unless-zero! 9 33))))
(def check-fixnums!
  (fn ()
    (do (or! asm 9 0 1)
        (check-fixnum! 9))))

; Pairs.

; `first` is the word 1 below the tagged pointer, `rest` the word 7 above.
(def emit-pair-field!
  (fn (offset)
    (let ((done (label)))
      (do (compare-immediate! asm 0 2)
          (branch-if! asm condition-equal done)
          (compare-tag! 0 1)
          (fail-unless! condition-equal 33)
          (load! asm 0 0 offset)
          (place! asm done)))))

(def emit-tag-test!
  (fn (tag)
    (do (compare-tag! 0 tag)
        (boolean! condition-equal))))

; Whether x0 is an object of this type: when it is not an object, the flags already say unequal.
(def emit-type-test!
  (fn (type)
    (let ((answer (label)))
      (do (compare-tag! 0 3)
          (branch-if! asm condition-not-equal answer)
          (load-byte! asm 9 0 -3)
          (compare-immediate! asm 9 type)
          (place! asm answer)
          (boolean! condition-equal)))))

; Arithmetic, on the tagged words: a fixnum is its value times 8.

(def emit-product!
  (fn ()
    (do (check-fixnums!)
        (shift-right-signed! asm 9 0 3)
        (multiply! asm 0 9 1))))

(def check-division!
  (fn ()
    (do (check-fixnums!)
        (fail-if-zero! 1 36))))
; The quotient of the words is that of the numbers, without its tag.
(def emit-quotient!
  (fn ()
    (do (check-division!)
        (divide! asm 9 0 1)
        (shift-left! asm 0 9 3))))
(def emit-remainder!
  (fn ()
    (do (check-division!)
        (divide! asm 9 0 1)
        (multiply-subtract! asm 0 9 1 0))))

; Leaves the count, which is from 0 to 63, in x9.
(def check-shift!
  (fn ()
    (do (check-fixnums!)
        (compare-immediate! asm 1 512)
        (fail-unless! condition-unsigned-below 37)
        (shift-right-signed! asm 9 1 3))))
(def emit-shift-left!
  (fn ()
    (do (check-shift!)
        (shift-left-register! asm 0 0 9))))
(def emit-shift-right!
  (fn ()
    (do (check-shift!)
        (shift-right-register! asm 0 0 9)
        (shift-right! asm 0 0 3)
        (shift-left! asm 0 0 3))))

; Objects. The header is 3 below the tagged pointer, and what follows it 5 above.

; The length of the object in the register, as a fixnum.
(def length!
  (fn (target object)
    (do (load! asm target object -3)
        (shift-right! asm target target 8)
        (shift-left! asm target target 3))))

(def emit-length!
  (fn (type)
    (do (check-object! 0 type 33)
        (length! 0 0))))

; x1 must be an index into the object in x0, which is of this type.
(def check-index!
  (fn (type)
    (do (check-object! 0 type 33)
        (check-fixnum! 1)
        (length! 10 0)
        (compare! asm 1 10)
        (fail-unless! condition-unsigned-below 34))))

; The address of the byte at the index x1 of the object in x0, less 5, into x9.
(def byte-address!
  (fn ()
    (do (shift-right! asm 9 1 3)
        (add! asm 9 0 9))))

(def emit-byte-get!
  (fn (type)
    (do (check-index! type)
        (byte-address!)
        (load-byte! asm 9 9 5)
        (shift-left! asm 0 9 3))))

(def emit-bytes-set!
  (fn ()
    (do (check-index! 3)
        (check-fixnum! 2)
        (compare-immediate! asm 2 2048)
        (fail-unless! condition-unsigned-below 35)
        (byte-address!)
        (shift-right! asm 10 2 3)
        (store-byte! asm 10 9 5)
        (nil! 0))))

(def emit-vector-get!
  (fn ()
    (do (check-index! 4)
        (add! asm 9 0 1)
        (load! asm 0 9 5))))
(def emit-vector-set!
  (fn ()
    (do (check-index! 4)
        (add! asm 9 0 1)
        (store! asm 2 9 5)
        (nil! 0))))

; x0 must be a length: a fixnum that is not negative. One of 2^32 or more is out of memory.
(def check-length!
  (fn ()
    (do (check-fixnum! 0)
        (compare-immediate! asm 0 0)
        (fail-unless! condition-at-least 35)
        (shift-right! asm 9 0 35)
        (fail-unless-zero! 9 39))))

; Allocates an object of x22 bytes, header and padding apart, and writes its header: the address of
; the object, not yet tagged, is left in x0.
(def allocate-bytes!
  (fn (type)
    (do (add-immediate! asm 0 22 15)
        (shift-right! asm 0 0 3)
        (shift-left! asm 0 0 3)
        (allocate!)
        (shift-left! asm 9 22 8)
        (add-immediate! asm 9 9 type)
        (store! asm 9 0 0))))

; New memory is zero, and is never used again, so there is nothing to clear.
(def emit-bytes!
  (fn ()
    (do (check-length!)
        (shift-right! asm 22 0 3)
        (allocate-bytes! 3)
        (add-immediate! asm 0 0 3))))

; The tagged length is 8 times the number of elements, which is their size.
(def emit-vector!
  (fn ()
    (let ((again (label))
          (done (label)))
      (do (check-length!)
          (move! asm 21 0)
          (add-immediate! asm 0 21 8)
          (allocate!)
          (shift-right! asm 22 21 3)
          (shift-left! asm 9 22 8)
          (add-immediate! asm 9 9 4)
          (store! asm 9 0 0)
          (add-immediate! asm 10 0 8)
          (add! asm 11 10 21)
          (nil! 12)
          (place! asm again)
          (compare! asm 10 11)
          (branch-if! asm condition-equal done)
          (store-moving-after! asm 12 10 8)
          (branch! asm again)
          (place! asm done)
          (add-immediate! asm 0 0 3)))))

; Fails if one of the x22 bytes of the bytevector in x21 is above 127.
(def check-ascii!
  (fn ()
    (let ((again (label))
          (done (label)))
      (do (add-immediate! asm 10 21 5)
          (add! asm 11 10 22)
          (place! asm again)
          (compare! asm 10 11)
          (branch-if! asm condition-equal done)
          (load-byte! asm 12 10 0)
          (add-immediate! asm 10 10 1)
          (compare-immediate! asm 12 128)
          (fail-unless! condition-unsigned-below 35)
          (branch! asm again)
          (place! asm done)))))

(def emit-bytes->string!
  (fn ()
    (let ((again (label))
          (done (label)))
      (do (check-object! 0 3 33)
          (check-fixnum! 1)
          (length! 10 0)
          (compare! asm 1 10)
          (fail-unless! condition-unsigned-at-most 35)
          (move! asm 21 0)
          (shift-right! asm 22 1 3)
          (check-ascii!)
          (allocate-bytes! 2)
          (add-immediate! asm 10 21 5)
          (add-immediate! asm 11 0 8)
          (move! asm 12 22)
          (place! asm again)
          (branch-if-zero! asm 12 done)
          (load-byte! asm 13 10 0)
          (store-byte! asm 13 11 0)
          (add-immediate! asm 10 10 1)
          (add-immediate! asm 11 11 1)
          (subtract-immediate! asm 12 12 1)
          (branch! asm again)
          (place! asm done)
          (add-immediate! asm 0 0 3)))))

(def emit-symbol-name!
  (fn ()
    (do (check-object! 0 1 33)
        (load! asm 0 0 5))))

; What only compiled code has.

; A symbol is a header of type 1 and its name.
(def emit-make-symbol!
  (fn ()
    (do (move! asm 21 0)
        (raw! 0 16)
        (allocate!)
        (movz! asm 9 1 0)
        (store! asm 9 0 0)
        (store! asm 21 0 8)
        (add-immediate! asm 0 0 3))))

; The address of the object, as a fixnum.
(def emit-address-of!
  (fn ()
    (do (shift-right! asm 0 0 3)
        (shift-left! asm 0 0 3)
        (shift-left! asm 0 0 3))))

(def emit-load-byte!
  (fn ()
    (do (shift-right-signed! asm 9 0 3)
        (load-byte! asm 0 9 0)
        (shift-left! asm 0 0 3))))
(def emit-load-word!
  (fn ()
    (do (shift-right-signed! asm 9 0 3)
        (load! asm 0 9 0)
        (shift-left! asm 0 0 3))))

; A word that the system left in the data, as a fixnum.
(def emit-raw-slot!
  (fn (slot)
    (do (load-slot! 0 slot)
        (shift-left! asm 0 0 3))))

; The operands are the number of the system call and its six arguments, all fixnums. The value is
; what the system returns, or minus the number of its error.
(def untag-into!
  (fn (target source) (shift-right-signed! asm target source 3)))
(def emit-syscall!
  (fn ()
    (do (untag-into! (system-call-register) 0)
        (untag-into! 0 1)
        (untag-into! 1 2)
        (untag-into! 2 3)
        (untag-into! 3 4)
        (untag-into! 4 5)
        (untag-into! 5 6)
        (trap!)
        (shift-left! asm 0 0 3))))

(def emit-primitive!
  (fn (name)
    (cond ((identical? name 'pair) (do (move! asm 21 0) (move! asm 22 1) (make-pair!)))
          ((identical? name 'first) (emit-pair-field! -1))
          ((identical? name 'rest) (emit-pair-field! 7))
          ((identical? name 'pair?) (emit-tag-test! 1))
          ((identical? name 'integer?) (emit-tag-test! 0))
          ((identical? name 'identical?)
           (do (compare! asm 0 1) (boolean! condition-equal)))
          ((identical? name 'symbol?) (emit-type-test! 1))
          ((identical? name 'string?) (emit-type-test! 2))
          ((identical? name 'bytes?) (emit-type-test! 3))
          ((identical? name 'vector?) (emit-type-test! 4))
          ((identical? name '+) (do (check-fixnums!) (add! asm 0 0 1)))
          ((identical? name '-) (do (check-fixnums!) (subtract! asm 0 0 1)))
          ((identical? name '*) (emit-product!))
          ((identical? name 'quotient) (emit-quotient!))
          ((identical? name 'remainder) (emit-remainder!))
          ((identical? name '<)
           (do (check-fixnums!) (compare! asm 0 1) (boolean! condition-below)))
          ((identical? name 'bit-and) (do (check-fixnums!) (and! asm 0 0 1)))
          ((identical? name 'bit-or) (do (check-fixnums!) (or! asm 0 0 1)))
          ((identical? name 'shift-left) (emit-shift-left!))
          ((identical? name 'shift-right) (emit-shift-right!))
          ((identical? name 'string-length) (emit-length! 2))
          ((identical? name 'string-byte) (emit-byte-get! 2))
          ((identical? name 'bytes->string) (emit-bytes->string!))
          ((identical? name 'bytes) (emit-bytes!))
          ((identical? name 'bytes-length) (emit-length! 3))
          ((identical? name 'bytes-get) (emit-byte-get! 3))
          ((identical? name 'bytes-set!) (emit-bytes-set!))
          ((identical? name 'vector) (emit-vector!))
          ((identical? name 'vector-length) (emit-length! 4))
          ((identical? name 'vector-get) (emit-vector-get!))
          ((identical? name 'vector-set!) (emit-vector-set!))
          ((identical? name 'symbol-name) (emit-symbol-name!))
          ((identical? name 'make-symbol) (emit-make-symbol!))
          ((identical? name 'address-of) (emit-address-of!))
          ((identical? name 'load-byte) (emit-load-byte!))
          ((identical? name 'load-word) (emit-load-word!))
          ((identical? name 'argument-count) (emit-raw-slot! argument-count-slot))
          ((identical? name 'argument-vector) (emit-raw-slot! argument-vector-slot))
          ((identical? name 'syscall) (emit-syscall!))
          (t (panic "a primitive without code")))))
