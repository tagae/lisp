; The prelude: the library that the compiler is written with. The interpreter loads it before the
; compiler, and the compiler compiles it into every executable.
;
; It is Lisp-0, with nothing but the primitives under it. A function recurses only in tail position,
; however long what it goes through: the stack is limited, and the length of a list is not. Nothing
; is ever freed, so a function allocates no more than it has to.

(def not (fn [x] (if x nil t)))

; Numbers. Equal integers are `identical?`, and `<` is a primitive.

(def > (fn [a b] (< b a)))
(def <= (fn [a b] (not (< b a))))
(def >= (fn [a b] (not (< a b))))

; Lists.

; Its arguments, as a list.
(def list (fn elements elements))

(def second (fn [list] (first (rest list))))
(def third (fn [list] (first (rest (rest list)))))

(def length-from
  (fn [list count]
    (if list (length-from (rest list) (+ count 1)) count)))
(def length (fn [list] (length-from list 0)))

; The elements of `list` in reverse order, followed by `tail`.
(def reverse-onto
  (fn [list tail]
    (if list (reverse-onto (rest list) (pair (first list) tail)) tail)))
(def reverse (fn [list] (reverse-onto list nil)))

(def append (fn [front back] (reverse-onto (reverse front) back)))

; (f element) for each element, from the first on.
(def map-reversed
  (fn [f list results]
    (if list (map-reversed f (rest list) (pair (f (first list)) results)) results)))
(def map (fn [f list] (reverse (map-reversed f list nil))))

; The element at the index, from 0, or `nil` past the end.
(def nth (fn [list i] (if (< 0 i) (nth (rest list) (- i 1)) (first list))))

; The first of the lists in `entries` that starts with x, or `nil`.
(def entry-of
  (fn [x entries]
    (cond ((not entries) nil)
          ((identical? (first (first entries)) x) (first entries))
          (t (entry-of x (rest entries))))))

; Whether an element of the list is `identical?` to x.
(def member?
  (fn [x list]
    (and list (or (identical? x (first list)) (member? x (rest list))))))

; Strings and bytevectors.

(def string-equal-from?
  (fn [a b i]
    (or (identical? i (string-length a))
        (and (identical? (string-byte a i) (string-byte b i))
             (string-equal-from? a b (+ i 1))))))
(def string=?
  (fn [a b]
    (and (identical? (string-length a) (string-length b))
         (string-equal-from? a b 0))))

; What is made of bytes is listed back to front: a function whose name ends in `-onto` gives its
; bytes as a list, followed by those in `tail`.

; The first `count` bytes of the string.
(def string-onto
  (fn [string count tail]
    (if (< 0 count)
        (string-onto string (- count 1) (pair (string-byte string (- count 1)) tail))
        tail)))
(def string->bytes (fn [string] (bytes (string-onto string (string-length string) nil))))

; The string of a list of bytes.
(def list->string (fn [list] (bytes->string (bytes list))))

; The bytes of `source` from its index `start` up to `end`.
(def range-onto
  (fn [source start end tail]
    (if (< start end)
        (range-onto source start (- end 1) (pair (bytes-get source (- end 1)) tail))
        tail)))

; The low 32 bits of a number, most significant byte first.
(def big-32-onto
  (fn [n tail]
    (pair (bit-and (shift-right n 24) 255)
          (pair (bit-and (shift-right n 16) 255)
                (pair (bit-and (shift-right n 8) 255)
                      (pair (bit-and n 255) tail))))))

; A bytevector of so many zeros.
(def zeros
  (fn [count]
    (if (< 0 count)
        (let [half (zeros (quotient count 2))]
          (bytes (pair half (pair half (if (identical? (bit-and count 1) 0) nil '(0))))))
        (bytes nil))))

; A number from 0 to 2^30 - 1 that depends only on the bytes of the string.
(def string-hash-from
  (fn [string i hash]
    (if (< i (string-length string))
        (string-hash-from string
                          (+ i 1)
                          (bit-and (+ (* hash 31) (string-byte string i)) 0x3FFFFFFF))
        hash)))
(def string-hash (fn [string] (string-hash-from string 0 0)))

; Tables from strings to values, by the contents of the string. A table is `nil`, which is empty, or
; an entry and two tables, (entry left . right), where an entry is (key . value). The way down to a
; key is the bits of its hash, the lowest first: left for 0 and right for 1.

(def table-entry
  (fn [table key hash]
    (cond ((not table) nil)
          ((string=? (first (first table)) key) (first table))
          (t (table-entry (if (identical? (bit-and hash 1) 0) (second table) (rest (rest table)))
                          key
                          (shift-right hash 1))))))
; The value of the key, or `nil` if it has none.
(def table-get (fn [table key] (rest (table-entry table key (string-hash key)))))

; The table with the value for the key, instead of any that it had. It shares with `table` all but
; the way down to the key.
(def table-with-hash
  (fn [table key value hash]
    (let [left (second table)
          right (rest (rest table))]
      (cond ((or (not table) (string=? (first (first table)) key))
             (pair (pair key value) (pair left right)))
            ((identical? (bit-and hash 1) 0)
             (pair (first table)
                   (pair (table-with-hash left key value (shift-right hash 1)) right)))
            (t (pair (first table)
                     (pair left (table-with-hash right key value (shift-right hash 1)))))))))
(def table-with
  (fn [table key value] (table-with-hash table key value (string-hash key))))

; Output.

(def print (fn [kernel string] (write kernel 1 (string->bytes string))))
(def print-error (fn [kernel string] (write kernel 2 (string->bytes string))))

; SHA-256, on 32-bit words held in fixnums. A block of 64 bytes allocates no more than two lists of
; 8 words: the state and the schedule are in the parameters of the rounds.

; The state before any block, and a constant for each round.
(def sha256-start
  '(0x6a09e667 0xbb67ae85 0x3c6ef372 0xa54ff53a 0x510e527f 0x9b05688c 0x1f83d9ab 0x5be0cd19))
(def sha256-constants
  '(0x428a2f98 0x71374491 0xb5c0fbcf 0xe9b5dba5 0x3956c25b 0x59f111f1 0x923f82a4 0xab1c5ed5
    0xd807aa98 0x12835b01 0x243185be 0x550c7dc3 0x72be5d74 0x80deb1fe 0x9bdc06a7 0xc19bf174
    0xe49b69c1 0xefbe4786 0x0fc19dc6 0x240ca1cc 0x2de92c6f 0x4a7484aa 0x5cb0a9dc 0x76f988da
    0x983e5152 0xa831c66d 0xb00327c8 0xbf597fc7 0xc6e00bf3 0xd5a79147 0x06ca6351 0x14292967
    0x27b70a85 0x2e1b2138 0x4d2c6dfc 0x53380d13 0x650a7354 0x766a0abb 0x81c2c92e 0x92722c85
    0xa2bfe8a1 0xa81a664b 0xc24b8b70 0xc76c51a3 0xd192e819 0xd6990624 0xf40e3585 0x106aa070
    0x19a4c116 0x1e376c08 0x2748774c 0x34b0bcb5 0x391c0cb3 0x4ed8aa4a 0x5b9cca4f 0x682e6ff3
    0x748f82ee 0x78a5636f 0x84c87814 0x8cc70208 0x90befffa 0xa4506ceb 0xbef9a3f7 0xc67178f2))

(def xor (fn [a b] (- (bit-or a b) (bit-and a b))))
(def xor3 (fn [a b c] (xor a (xor b c))))
(def sum32 (fn [a b] (bit-and (+ a b) 0xFFFFFFFF)))

; Rotates a 32-bit word to the right. It masks before it shifts left, to stay in the fixnum range.
(def rotate32
  (fn [word count]
    (bit-or (shift-right word count)
            (shift-left (bit-and word (- (shift-left 1 count) 1)) (- 32 count)))))

; The 32-bit word at `at`, most significant byte first.
(def big-endian-32
  (fn [bytes at]
    (bit-or (bit-or (shift-left (bytes-get bytes at) 24)
                    (shift-left (bytes-get bytes (+ at 1)) 16))
            (bit-or (shift-left (bytes-get bytes (+ at 2)) 8)
                    (bytes-get bytes (+ at 3))))))

(def sum-each
  (fn [a b] (if a (pair (sum32 (first a) (first b)) (sum-each (rest a) (rest b))))))

; The state after the rounds whose constants are given. It is `state`, as it was before the block,
; plus what the rounds make of it in `a` to `h`. The next 16 words of the schedule are in `w0` to
; `w15`: first those of the block, and then each is made from the 16 before it.
(def sha256-rounds
  (fn [constants state a b c d e f g h w0 w1 w2 w3 w4 w5 w6 w7 w8 w9 w10 w11 w12 w13 w14 w15]
    (if constants
        (let [one (sum32 (sum32 h (xor3 (rotate32 e 6) (rotate32 e 11) (rotate32 e 25)))
                         (sum32 (xor (bit-and e f) (bit-and (- 0xFFFFFFFF e) g))
                                (sum32 (first constants) w0)))
              two (sum32 (xor3 (rotate32 a 2) (rotate32 a 13) (rotate32 a 22))
                         (xor3 (bit-and a b) (bit-and a c) (bit-and b c)))
              early (xor3 (rotate32 w1 7) (rotate32 w1 18) (shift-right w1 3))
              late (xor3 (rotate32 w14 17) (rotate32 w14 19) (shift-right w14 10))
              w16 (sum32 (sum32 w0 early) (sum32 w9 late))]
          (sha256-rounds (rest constants) state
                         (sum32 one two) a b c (sum32 d one) e f g
                         w1 w2 w3 w4 w5 w6 w7 w8 w9 w10 w11 w12 w13 w14 w15 w16))
        (sum-each state (list a b c d e f g h)))))

; The state after `count` blocks, of 64 bytes each, from `at` on.
(def sha256-blocks
  (fn [state source at count]
    (if (< 0 count)
        (sha256-blocks
          (sha256-rounds
            sha256-constants state
            (nth state 0) (nth state 1) (nth state 2) (nth state 3)
            (nth state 4) (nth state 5) (nth state 6) (nth state 7)
            (big-endian-32 source at) (big-endian-32 source (+ at 4))
            (big-endian-32 source (+ at 8)) (big-endian-32 source (+ at 12))
            (big-endian-32 source (+ at 16)) (big-endian-32 source (+ at 20))
            (big-endian-32 source (+ at 24)) (big-endian-32 source (+ at 28))
            (big-endian-32 source (+ at 32)) (big-endian-32 source (+ at 36))
            (big-endian-32 source (+ at 40)) (big-endian-32 source (+ at 44))
            (big-endian-32 source (+ at 48)) (big-endian-32 source (+ at 52))
            (big-endian-32 source (+ at 56)) (big-endian-32 source (+ at 60)))
          source
          (+ at 64)
          (- count 1))
        state)))

; The end of a message of `length` bytes, padded to one block or two: the `left` bytes from `at` on,
; the byte 0x80, zeros and the length of the whole message in bits, in 8 bytes.
(def sha256-end
  (fn [source at left length]
    (let [bits (big-32-onto (shift-right length 29) (big-32-onto (shift-left length 3) nil))
          padding (zeros (- (if (< left 56) 55 119) left))]
      (bytes (range-onto source at (+ at left) (pair 0x80 (pair padding bits)))))))

(def words-onto
  (fn [words tail] (if words (big-32-onto (first words) (words-onto (rest words) tail)) tail)))

; The digest, a bytevector of 32 bytes, of the `count` bytes of the bytevector from `start` on.
(def sha256
  (fn [source start count]
    (let [blocks (quotient count 64)
          whole (sha256-blocks sha256-start source start blocks)
          end (sha256-end source (+ start (* blocks 64)) (bit-and count 63) count)]
      (bytes (words-onto (sha256-blocks whole end 0 (quotient (bytes-length end) 64)) nil)))))
