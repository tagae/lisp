; The prelude: the library that the compiler is written with. The interpreter loads it before the
; compiler, and the compiler compiles it into every executable.
;
; It is Lisp-0, with nothing but the primitives under it. A function recurses only in tail position,
; however long what it goes through: the stack is limited, and the length of a list is not. Nothing
; is ever freed, so a function allocates no more than it has to.

(def not (fn (x) (if x nil t)))

; Numbers. Equal integers are `identical?`, and `<` is a primitive.

(def > (fn (a b) (< b a)))
(def <= (fn (a b) (not (< b a))))
(def >= (fn (a b) (not (< a b))))

; Lists.

(def second (fn (list) (first (rest list))))

(def length-from
  (fn (list count)
    (if list (length-from (rest list) (+ count 1)) count)))
(def length (fn (list) (length-from list 0)))

; The elements of `list` in reverse order, followed by `tail`.
(def reverse-onto
  (fn (list tail)
    (if list (reverse-onto (rest list) (pair (first list) tail)) tail)))
(def reverse (fn (list) (reverse-onto list nil)))

(def append (fn (front back) (reverse-onto (reverse front) back)))

; (f element) for each element, from the first on.
(def map-reversed
  (fn (f list results)
    (if list (map-reversed f (rest list) (pair (f (first list)) results)) results)))
(def map (fn (f list) (reverse (map-reversed f list nil))))

; (f (f (f initial first) second) ...)
(def reduce
  (fn (f initial list)
    (if list (reduce f (f initial (first list)) (rest list)) initial)))

; Whether an element of the list is `identical?` to x.
(def member?
  (fn (x list)
    (and list (or (identical? x (first list)) (member? x (rest list))))))

; Strings and bytevectors.

(def string-equal-from?
  (fn (a b i)
    (or (identical? i (string-length a))
        (and (identical? (string-byte a i) (string-byte b i))
             (string-equal-from? a b (+ i 1))))))
(def string=?
  (fn (a b)
    (and (identical? (string-length a) (string-length b))
         (string-equal-from? a b 0))))

; Writes the bytes of `string` into `target`, from its index `at` on.
(def string-copy-from!
  (fn (string target at i)
    (if (< i (string-length string))
        (do (bytes-set! target (+ at i) (string-byte string i))
            (string-copy-from! string target at (+ i 1))))))
(def string-copy! (fn (string target at) (string-copy-from! string target at 0)))

; Writes the first `count` bytes of `source` into `target`, from its index `at` on. The two must not
; be the same bytevector.
(def bytes-copy-from!
  (fn (source target at count i)
    (if (< i count)
        (do (bytes-set! target (+ at i) (bytes-get source i))
            (bytes-copy-from! source target at count (+ i 1))))))
(def bytes-copy!
  (fn (source target at count) (bytes-copy-from! source target at count 0)))

(def string->bytes
  (fn (string)
    (let ((copy (bytes (string-length string))))
      (do (string-copy! string copy 0)
          copy))))

(def string-append
  (fn (a b)
    (let ((joined (bytes (+ (string-length a) (string-length b)))))
      (do (string-copy! a joined 0)
          (string-copy! b joined (string-length a))
          (bytes->string joined (bytes-length joined))))))

; A number from 0 to 2^30 - 1 that depends only on the bytes of the string.
(def string-hash-from
  (fn (string i hash)
    (if (< i (string-length string))
        (string-hash-from string
                          (+ i 1)
                          (bit-and (+ (* hash 31) (string-byte string i)) 0x3FFFFFFF))
        hash)))
(def string-hash (fn (string) (string-hash-from string 0 0)))

; Buffers: sequences of bytes that grow at the end. A buffer is a vector of a bytevector, which may
; be longer than what it holds, and of the number of bytes that it holds. An index is below that
; number.

(def buffer
  (fn ()
    (let ((new (vector 2)))
      (do (vector-set! new 0 (bytes 16))
          (vector-set! new 1 0)
          new))))
(def buffer-length (fn (buffer) (vector-get buffer 1)))
; The bytevector that holds the bytes, from its index 0 on, for reading without a copy. It changes
; as the buffer grows.
(def buffer-storage (fn (buffer) (vector-get buffer 0)))
(def buffer-get (fn (buffer i) (bytes-get (vector-get buffer 0) i)))
(def buffer-set! (fn (buffer i byte) (bytes-set! (vector-get buffer 0) i byte)))

(def capacity-for
  (fn (capacity needed)
    (if (< capacity needed) (capacity-for (* capacity 2) needed) capacity)))

; Makes room for `count` bytes more.
(def buffer-reserve!
  (fn (buffer count)
    (let ((old (vector-get buffer 0))
          (needed (+ (buffer-length buffer) count)))
      (if (< (bytes-length old) needed)
          (let ((new (bytes (capacity-for (bytes-length old) needed))))
            (do (bytes-copy! old new 0 (buffer-length buffer))
                (vector-set! buffer 0 new)))))))

(def buffer-push!
  (fn (buffer byte)
    (do (buffer-reserve! buffer 1)
        (bytes-set! (vector-get buffer 0) (buffer-length buffer) byte)
        (vector-set! buffer 1 (+ (buffer-length buffer) 1)))))

; The first `count` bytes of `source`.
(def buffer-add-prefix!
  (fn (buffer source count)
    (do (buffer-reserve! buffer count)
        (bytes-copy! source (vector-get buffer 0) (buffer-length buffer) count)
        (vector-set! buffer 1 (+ (buffer-length buffer) count)))))
(def buffer-add-bytes!
  (fn (buffer source) (buffer-add-prefix! buffer source (bytes-length source))))

(def buffer-add-string!
  (fn (buffer string)
    (do (buffer-reserve! buffer (string-length string))
        (string-copy! string (vector-get buffer 0) (buffer-length buffer))
        (vector-set! buffer 1 (+ (buffer-length buffer) (string-length string))))))

; What the buffer holds, as a new bytevector of that length.
(def buffer->bytes
  (fn (buffer)
    (let ((copy (bytes (buffer-length buffer))))
      (do (bytes-copy! (vector-get buffer 0) copy 0 (buffer-length buffer))
          copy))))

; What the buffer holds, as a string. All of it must be ASCII.
(def buffer->string
  (fn (buffer) (bytes->string (vector-get buffer 0) (buffer-length buffer))))

; Writing numbers.

; The digits of a number that is 0 or less, before `digits`. Going down from 0 rather than up covers
; the smallest fixnum, which has no positive counterpart.
(def decimal-digits
  (fn (number digits)
    (let ((more (pair (- 48 (remainder number 10)) digits))
          (left (quotient number 10)))
      (if (identical? left 0) more (decimal-digits left more)))))

(def push-all!
  (fn (buffer list)
    (if list
        (do (buffer-push! buffer (first list))
            (push-all! buffer (rest list))))))

(def integer->string
  (fn (number)
    (let ((text (buffer)))
      (do (if (< number 0) (buffer-push! text 45))
          (push-all! text (decimal-digits (if (< number 0) number (- 0 number)) nil))
          (buffer->string text)))))

; Tables from strings to values, by the contents of the string. A table is a vector of the number of
; its keys, a vector of keys and a vector of values, the two of a size that is a power of two. A key
; is at the slot that its hash names, or at the first free one after it. `nil` marks a free slot.
; A table cannot be gone through, so that nothing can come to depend on the order of its slots.

(def table-of-size
  (fn (size)
    (let ((new (vector 3)))
      (do (vector-set! new 0 0)
          (vector-set! new 1 (vector size))
          (vector-set! new 2 (vector size))
          new))))
(def table (fn () (table-of-size 8)))

; The slot of `key`, or the free slot where it would go.
(def probe
  (fn (keys key slot)
    (let ((found (vector-get keys slot)))
      (if (or (not found) (string=? found key))
          slot
          (probe keys key (bit-and (+ slot 1) (- (vector-length keys) 1)))))))
(def table-slot
  (fn (table key)
    (let ((keys (vector-get table 1)))
      (probe keys key (bit-and (string-hash key) (- (vector-length keys) 1))))))

; The value of the key, or `nil` if it has none.
(def table-get
  (fn (table key)
    (vector-get (vector-get table 2) (table-slot table key))))

(def table-move!
  (fn (from to slot)
    (if (< slot (vector-length (vector-get from 1)))
        (let ((key (vector-get (vector-get from 1) slot)))
          (do (if key (table-set! to key (vector-get (vector-get from 2) slot)))
              (table-move! from to (+ slot 1)))))))

; Doubles the number of slots.
(def table-grow!
  (fn (table)
    (let ((larger (table-of-size (* 2 (vector-length (vector-get table 1))))))
      (do (table-move! table larger 0)
          (vector-set! table 1 (vector-get larger 1))
          (vector-set! table 2 (vector-get larger 2))))))

; A table is never more than half full, which keeps the searches short.
(def table-set!
  (fn (table key value)
    (let ((slot (table-slot table key)))
      (do (vector-set! (vector-get table 2) slot value)
          (if (not (vector-get (vector-get table 1) slot))
              (do (vector-set! (vector-get table 1) slot key)
                  (vector-set! table 0 (+ (vector-get table 0) 1))
                  (if (< (vector-length (vector-get table 1)) (* 2 (vector-get table 0)))
                      (table-grow! table))))))))

; Output.

(def print (fn (string) (write 1 (string->bytes string))))
(def print-error (fn (string) (write 2 (string->bytes string))))

; Vectors.

(def vector-fill-from!
  (fn (vector list i)
    (if list
        (do (vector-set! vector i (first list))
            (vector-fill-from! vector (rest list) (+ i 1)))
        vector)))
(def list->vector (fn (list) (vector-fill-from! (vector (length list)) list 0)))

; SHA-256, on 32-bit words held in fixnums. It allocates a few small objects for each call, and
; nothing for each block of 64 bytes.

(def sha256-constants
  (list->vector
    '(0x428a2f98 0x71374491 0xb5c0fbcf 0xe9b5dba5 0x3956c25b 0x59f111f1 0x923f82a4 0xab1c5ed5
      0xd807aa98 0x12835b01 0x243185be 0x550c7dc3 0x72be5d74 0x80deb1fe 0x9bdc06a7 0xc19bf174
      0xe49b69c1 0xefbe4786 0x0fc19dc6 0x240ca1cc 0x2de92c6f 0x4a7484aa 0x5cb0a9dc 0x76f988da
      0x983e5152 0xa831c66d 0xb00327c8 0xbf597fc7 0xc6e00bf3 0xd5a79147 0x06ca6351 0x14292967
      0x27b70a85 0x2e1b2138 0x4d2c6dfc 0x53380d13 0x650a7354 0x766a0abb 0x81c2c92e 0x92722c85
      0xa2bfe8a1 0xa81a664b 0xc24b8b70 0xc76c51a3 0xd192e819 0xd6990624 0xf40e3585 0x106aa070
      0x19a4c116 0x1e376c08 0x2748774c 0x34b0bcb5 0x391c0cb3 0x4ed8aa4a 0x5b9cca4f 0x682e6ff3
      0x748f82ee 0x78a5636f 0x84c87814 0x8cc70208 0x90befffa 0xa4506ceb 0xbef9a3f7 0xc67178f2)))

(def xor (fn (a b) (- (bit-or a b) (bit-and a b))))
(def xor3 (fn (a b c) (xor a (xor b c))))
(def sum32 (fn (a b) (bit-and (+ a b) 0xFFFFFFFF)))

; Rotates a 32-bit word to the right. It masks before it shifts left, to stay in the fixnum range.
(def rotate32
  (fn (word count)
    (bit-or (shift-right word count)
            (shift-left (bit-and word (- (shift-left 1 count) 1)) (- 32 count)))))

; The 32-bit word at `at`, most significant byte first.
(def big-endian-32
  (fn (bytes at)
    (bit-or (bit-or (shift-left (bytes-get bytes at) 24)
                    (shift-left (bytes-get bytes (+ at 1)) 16))
            (bit-or (shift-left (bytes-get bytes (+ at 2)) 8)
                    (bytes-get bytes (+ at 3))))))
(def set-big-endian-32!
  (fn (bytes at word)
    (do (bytes-set! bytes at (shift-right word 24))
        (bytes-set! bytes (+ at 1) (bit-and (shift-right word 16) 255))
        (bytes-set! bytes (+ at 2) (bit-and (shift-right word 8) 255))
        (bytes-set! bytes (+ at 3) (bit-and word 255)))))

; The schedule is a vector of 64 words: the 16 of the block, and 48 made from them.
(def sha256-load!
  (fn (schedule source at i)
    (if (< i 16)
        (do (vector-set! schedule i (big-endian-32 source (+ at (* i 4))))
            (sha256-load! schedule source at (+ i 1))))))

(def sha256-extend!
  (fn (schedule i)
    (if (< i 64)
        (let ((early (vector-get schedule (- i 15)))
              (late (vector-get schedule (- i 2))))
          (do (vector-set!
                schedule
                i
                (sum32 (sum32 (vector-get schedule (- i 16))
                              (xor3 (rotate32 early 7) (rotate32 early 18) (shift-right early 3)))
                       (sum32 (vector-get schedule (- i 7))
                              (xor3 (rotate32 late 17) (rotate32 late 19) (shift-right late 10)))))
              (sha256-extend! schedule (+ i 1)))))))

(def sha256-add!
  (fn (state i word) (vector-set! state i (sum32 (vector-get state i) word))))

(def sha256-rounds!
  (fn (state schedule i a b c d e f g h)
    (if (< i 64)
        (let ((one (sum32 (sum32 h (xor3 (rotate32 e 6) (rotate32 e 11) (rotate32 e 25)))
                          (sum32 (xor (bit-and e f) (bit-and (- 0xFFFFFFFF e) g))
                                 (sum32 (vector-get sha256-constants i) (vector-get schedule i)))))
              (two (sum32 (xor3 (rotate32 a 2) (rotate32 a 13) (rotate32 a 22))
                          (xor3 (bit-and a b) (bit-and a c) (bit-and b c)))))
          (sha256-rounds! state schedule (+ i 1) (sum32 one two) a b c (sum32 d one) e f g))
        (do (sha256-add! state 0 a)
            (sha256-add! state 1 b)
            (sha256-add! state 2 c)
            (sha256-add! state 3 d)
            (sha256-add! state 4 e)
            (sha256-add! state 5 f)
            (sha256-add! state 6 g)
            (sha256-add! state 7 h)))))

; Takes the 64 bytes at `at` into the state.
(def sha256-block!
  (fn (state schedule source at)
    (do (sha256-load! schedule source at 0)
        (sha256-extend! schedule 16)
        (sha256-rounds! state schedule 0
                        (vector-get state 0) (vector-get state 1) (vector-get state 2)
                        (vector-get state 3) (vector-get state 4) (vector-get state 5)
                        (vector-get state 6) (vector-get state 7)))))

(def sha256-blocks!
  (fn (state schedule source at count)
    (if (< 0 count)
        (do (sha256-block! state schedule source at)
            (sha256-blocks! state schedule source (+ at 64) (- count 1))))))

(def copy-range!
  (fn (source from target count i)
    (if (< i count)
        (do (bytes-set! target i (bytes-get source (+ from i)))
            (copy-range! source from target count (+ i 1))))))

; The end of the message, padded to one block or two: what is left of it, the byte 0x80, zeros and
; the length of the whole message in bits, in 8 bytes.
(def sha256-finish!
  (fn (state schedule source at left length)
    (let ((end (bytes 128))
          (blocks (if (< left 56) 1 2)))
      (do (copy-range! source at end left 0)
          (bytes-set! end left 0x80)
          (set-big-endian-32! end (- (* blocks 64) 8) (shift-right length 29))
          (set-big-endian-32! end (- (* blocks 64) 4) (bit-and (* length 8) 0xFFFFFFFF))
          (sha256-blocks! state schedule end 0 blocks)))))

(def sha256-digest-from!
  (fn (state digest i)
    (if (< i 8)
        (do (set-big-endian-32! digest (* i 4) (vector-get state i))
            (sha256-digest-from! state digest (+ i 1)))
        digest)))

; The digest, a bytevector of 32 bytes, of the `count` bytes of the bytevector from `start` on.
(def sha256
  (fn (source start count)
    (let ((state (list->vector '(0x6a09e667 0xbb67ae85 0x3c6ef372 0xa54ff53a
                                 0x510e527f 0x9b05688c 0x1f83d9ab 0x5be0cd19)))
          (schedule (vector 64))
          (blocks (quotient count 64)))
      (do (sha256-blocks! state schedule source start blocks)
          (sha256-finish! state schedule source (+ start (* blocks 64)) (remainder count 64) count)
          (sha256-digest-from! state (bytes 32) 0)))))
