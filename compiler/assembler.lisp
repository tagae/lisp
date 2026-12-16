; The assembler: the assembling of code into bytes, with labels for what is not known yet, and bytes
; as values, which the file writers use too. What is of the architecture is in a directory of its
; own, such as arm64/: the instructions, and what a reference means to them.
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

; A fault of the compiler, not of the program that it compiles. What finds one has no kernel to
; report it with, so it stops as any wrong call does: `first` of a string is `wrong type`.
(def panic (fn [message] (first message)))

; Bytes as values. A binary is `nil`, which is nothing, a byte, a bytevector, or a list of
; binaries, which follow each other.

(def add-binary!
  (fn [buffer binary]
    (cond ((not binary) nil)
          ((integer? binary) (buffer-push! buffer binary))
          ((pair? binary)
           (add-binary! buffer (first binary))
           (add-binary! buffer (rest binary)))
          (t (buffer-add-bytes! buffer binary)))))

(def binary->bytes
  (fn [binary]
    (let [all (buffer)]
      (add-binary! all binary)
      (buffer->bytes all))))

; The bytevector, followed by zeros up to `length` bytes.
(def padded
  (fn [content length] (list content (bytes (- length (bytes-length content))))))

; Numbers, least significant byte first.
(def little-16 (fn [n] (list (bit-and n 255) (bit-and (shift-right n 8) 255))))
(def little-32 (fn [n] (list (little-16 n) (little-16 (shift-right n 16)))))
(def little-64 (fn [n] (list (little-32 n) (little-32 (shift-right n 32)))))

(def align-up (fn [n alignment] (* (quotient (+ n (- alignment 1)) alignment) alignment)))

; The 32-bit number at `at` in a bytevector.
(def read-32
  (fn [bytes at]
    (bit-or (bit-or (bytes-get bytes at)
                    (shift-left (bytes-get bytes (+ at 1)) 8))
            (bit-or (shift-left (bytes-get bytes (+ at 2)) 16)
                    (shift-left (bytes-get bytes (+ at 3)) 24)))))
(def patch-32!
  (fn [bytes at n]
    (bytes-set! bytes at (bit-and n 255))
    (bytes-set! bytes (+ at 1) (bit-and (shift-right n 8) 255))
    (bytes-set! bytes (+ at 2) (bit-and (shift-right n 16) 255))
    (bytes-set! bytes (+ at 3) (bit-and (shift-right n 24) 255))))

; Labels and data.

; An array of `code` or `data`, and the offset there. Both are `nil` until the code that holds the
; label is assembled, which places it once and for all.
(def label (fn [] (array 2)))

(def data (fn [label alignment bytes] (list 'data label alignment bytes)))

; A word of data that holds `n`.
(def data-word
  (fn [label n] (data label 8 (binary->bytes (little-64 n)))))

; References, and the operands that the instructions of an architecture are made of.

; The `kind` of a reference is the architecture's: `reference-bits` says what each is for.
(def reference (fn [kind label word] (list kind label word)))

; The operand, which must fit in an unsigned field of so many bits.
(def field
  (fn [n bits]
    (if (and (>= n 0) (< n (shift-left 1 bits)))
        n
        (panic "an operand does not fit its instruction"))))

; The signed number in a field of so many bits, which it must fit.
(def signed-field
  (fn [n bits]
    (let [half (shift-left 1 (- bits 1))]
      (if (and (>= n (- 0 half)) (< n half))
          (bit-and n (- (shift-left 1 bits) 1))
          (panic "an operand is out of reach")))))

; Assembling.

(def place!
  (fn [label section offset]
    (if (array-get label 0) (panic "a label is placed twice"))
    (array-set! label 0 section)
    (array-set! label 1 offset)))

(def lay-out-data!
  (fn [label alignment content data]
    (let [end (buffer-length data)]
      (buffer-add-bytes! data (bytes (- (align-up end alignment) end)))
      (place! label 'data (buffer-length data))
      (buffer-add-bytes! data content))))

; Appends an instruction to the code. There are too many to make a binary of each.
(def emit-32!
  (fn [code word]
    (buffer-push! code (bit-and word 255))
    (buffer-push! code (bit-and (shift-right word 8) 255))
    (buffer-push! code (bit-and (shift-right word 16) 255))
    (buffer-push! code (bit-and (shift-right word 24) 255))))

; Lays out a fragment at the end of the code and of the data, and gives the references that it
; holds, each with its offset in the code, in front of those in `references`.
(def lay-out
  (fn [fragment code data references]
    (cond ((not fragment) references)
          ((integer? fragment) (emit-32! code fragment) references)
          ((not (pair? fragment))
           (place! fragment 'code (buffer-length code))
           references)
          ((identical? (first fragment) 'data)
           (lay-out-data! (second fragment) (third fragment) (third (rest fragment)) data)
           references)
          ((symbol? (first fragment))
           (let [offset (buffer-length code)]
             (emit-32! code (third fragment))
             (pair (pair offset fragment) references)))
          (t (lay-out-all fragment code data references)))))
(def lay-out-all
  (fn [fragments code data references]
    (if fragments
        (lay-out-all (rest fragments) code data (lay-out (first fragments) code data references))
        references)))

; The assembly of a fragment: its code and its data, as bytevectors, and the references in the code.
; It places the labels of the fragment, which can therefore be assembled only once.
(def assemble
  (fn [fragment]
    (let [code (buffer)
          data (buffer)
          references (lay-out fragment code data nil)]
      (list (buffer->bytes code) (buffer->bytes data) references))))
(def assembly-code (fn [assembly] (first assembly)))
(def assembly-data (fn [assembly] (second assembly)))

; Linking.

(def label-address
  (fn [label code-address data-address]
    (cond ((identical? (array-get label 0) 'code) (+ code-address (array-get label 1)))
          ((identical? (array-get label 0) 'data) (+ data-address (array-get label 1)))
          (t (panic "a label is not placed")))))

; Each reference is its offset, its kind, its label and its word. What to add to the word is the
; architecture's `reference-bits`.
(def link-references!
  (fn [code references code-address data-address]
    (if references
        (let [offset (first (first references))
              kind (second (first references))
              target (label-address (third (first references)) code-address data-address)]
          (patch-32! code
                     offset
                     (+ (read-32 code offset)
                        (reference-bits kind (+ code-address offset) target)))
          (link-references! code (rest references) code-address data-address)))))

; The code of the assembly, with its references filled in, for code and data loaded at these
; addresses.
(def link
  (fn [assembly code-address data-address]
    (let [code (bytes (bytes-length (assembly-code assembly)))]
      (bytes-copy! (assembly-code assembly) code 0 (bytes-length code))
      (link-references! code (third assembly) code-address data-address)
      code)))
