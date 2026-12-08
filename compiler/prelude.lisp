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

(def buffer-add-bytes!
  (fn (buffer source)
    (do (buffer-reserve! buffer (bytes-length source))
        (bytes-copy! source (vector-get buffer 0) (buffer-length buffer) (bytes-length source))
        (vector-set! buffer 1 (+ (buffer-length buffer) (bytes-length source))))))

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
