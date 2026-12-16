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
; - two fragments, `(per-system macos linux)`, of which the system to assemble for takes one
;
; Nothing here changes anything. The function of an instruction gives its fragment, so code is put
; together with `list`. `assemble` lays the code and the data out, which gives the places of the
; labels, and `link` makes the bytes once the addresses are known. Code reaches data relative to its
; own address, so it runs wherever it is loaded, as long as the data keeps its distance from it.
;
; No full 64-bit word is ever formed as one fixnum.

; A fault of the compiler, not of the program that it compiles. What finds one has no kernel to
; report it with, so it stops as any wrong call does: `first` of a string is `wrong type`.
(def panic (fn [message] (first message)))

; Bytes as values. A binary is `nil`, which is nothing, a byte, a bytevector, or a list of
; binaries, which follow each other.

; The parts of the binary, the last first, in front of `parts`.
(def binary-parts
  (fn [binary parts]
    (cond ((not binary) parts)
          ((pair? binary) (binary-parts (rest binary) (binary-parts (first binary) parts)))
          (t (pair binary parts)))))
(def binary->bytes (fn [binary] (bytes (reverse (binary-parts binary nil)))))

; The bytevector, followed by zeros up to `length` bytes.
(def padded
  (fn [content length]
    (if (< length (bytes-length content)) (panic "there is no room for the bytes"))
    (list content (zeros (- length (bytes-length content))))))

; Numbers, least significant byte first.
(def little-16 (fn [n] (list (bit-and n 255) (bit-and (shift-right n 8) 255))))
(def little-32-onto
  (fn [n tail]
    (pair (bit-and n 255)
          (pair (bit-and (shift-right n 8) 255)
                (pair (bit-and (shift-right n 16) 255)
                      (pair (bit-and (shift-right n 24) 255) tail))))))
(def little-32 (fn [n] (little-32-onto n nil)))
(def little-64 (fn [n] (list (little-32 n) (little-32 (shift-right n 32)))))

(def align-up (fn [n alignment] (* (quotient (+ n (- alignment 1)) alignment) alignment)))

; Labels and data.

; A label is an object of its own, told from all others by its identity, for a place that only one
; top-level form refers to. What any form can refer to has a name as its label: a symbol is the slot
; of the global of that name, and a string is a place of the compiler's, with a space in it, so that
; it is the name of no symbol.
(def label (fn [] (list 'label)))

(def data (fn [label alignment bytes] (list 'data label alignment bytes)))

; A word of data that holds `n`.
(def data-word
  (fn [label n] (data label 8 (binary->bytes (little-64 n)))))

; References, and the operands that the instructions of an architecture are made of.

; The `kind` of a reference is the architecture's: `reference-bits` says what each is for.
(def reference (fn [kind label word] (list kind label word)))

(def per-system (fn [macos linux] (list 'per-system macos linux)))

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

; Assembling goes through the forms, and for each gives a layout: a list of
;
; - the code of the form, as its words and references, the last first
; - the length of the code up to the end of the form
; - the parts of all the data so far, the last first
; - the length of the data
; - the places of the labels in the form, each as (label section . offset)
; - the places of the names so far, as a table
;
; where a section is `code` or `data`.

(def label-name (fn [label] (if (symbol? label) (symbol-name label) label)))

(def place-of
  (fn [label places names]
    (if (pair? label)
        (rest (entry-of label places))
        (table-get names (label-name label)))))

; `layout` is what is after the code in a layout, with the label at this place.
(def with-place
  (fn [layout label section offset]
    (let [size (second layout)
          places (third layout)
          names (nth layout 3)
          place (pair section offset)]
      (if (place-of label places names) (panic "a label is placed twice"))
      (if (pair? label)
          (list (first layout) size (pair (pair label place) places) names)
          (list (first layout) size places (table-with names (label-name label) place))))))

(def with-data
  (fn [layout label alignment content]
    (let [end (second layout)
          start (align-up end alignment)
          parts (pair content (pair (zeros (- start end)) (first layout)))]
      (with-place (list parts (+ start (bytes-length content)) (third layout) (nth layout 3))
                  label
                  'data
                  start))))

; The layout of the fragments, and then of those in each list of `pending`, after `code`, which is
; `offset` bytes from the start of all the code.
(def lay-out
  (fn [fragments pending system code offset layout]
    (let [fragment (first fragments)
          left (rest fragments)
          kind (if (pair? fragment) (first fragment))]
      (cond ((not fragments)
             (if pending
                 (lay-out (first pending) (rest pending) system code offset layout)
                 (pair code (pair offset layout))))
            ((not fragment) (lay-out left pending system code offset layout))
            ((integer? fragment)
             (lay-out left pending system (pair fragment code) (+ offset 4) layout))
            ((or (not (pair? fragment)) (identical? kind 'label))
             (lay-out left pending system code offset
                      (with-place layout fragment 'code offset)))
            ((identical? kind 'data)
             (lay-out left pending system code offset
                      (with-data layout (second fragment) (third fragment) (nth fragment 3))))
            ((identical? kind 'per-system)
             (lay-out (list (if (identical? system 'macos) (second fragment) (third fragment)))
                      (pair left pending)
                      system code offset layout))
            ((symbol? kind)
             (lay-out left pending system (pair fragment code) (+ offset 4) layout))
            (t (lay-out fragment (pair left pending) system code offset layout))))))

; The layouts of the forms, the last first, in front of those in `layouts`.
(def lay-out-forms
  (fn [forms system layouts]
    (if forms
        (let [before (first layouts)
              layout (list (third before) (nth before 3) nil (nth before 5))]
          (lay-out-forms (rest forms)
                         system
                         (pair (lay-out (list (first forms)) nil system nil (second before) layout)
                               layouts)))
        layouts)))

; The assembly, for the system, of a program as a list of top-level forms, each a fragment: the
; layouts of the forms, the last first, and the data as a bytevector.
(def assemble
  (fn [system forms]
    (let [layouts (lay-out-forms forms system '((nil 0 nil 0 nil nil)))]
      (pair layouts (bytes (reverse (third (first layouts))))))))
(def assembly-code-length (fn [assembly] (second (first (first assembly)))))
(def assembly-data (fn [assembly] (rest assembly)))

; Linking.

; The place that a symbol has when the program never defines the global: a slot of no value.
(def unbound-slot "unbound slot")

(def place-to-link
  (fn [label places names]
    (or (place-of label places names)
        (if (symbol? label) (place-of unbound-slot places names))
        (panic "a label is not placed"))))

; The word of an instruction at this address. What a reference adds to its word is the
; architecture's `reference-bits`.
(def linked-word
  (fn [instruction at places names code-address data-address]
    (if (integer? instruction)
        instruction
        (let [place (place-to-link (second instruction) places names)
              section (if (identical? (first place) 'code) code-address data-address)]
          (+ (third instruction)
             (reference-bits (first instruction) at (+ section (rest place))))))))

; The bytes of the code of a form, the last first, up to `end` in all the code.
(def link-code
  (fn [code end places names code-address data-address tail]
    (if code
        (let [at (- end 4)
              word (linked-word (first code) (+ code-address at) places names
                                code-address data-address)]
          (link-code (rest code) at places names code-address data-address
                     (little-32-onto word tail)))
        tail)))
(def link-forms
  (fn [layouts names code-address data-address tail]
    (if layouts
        (let [layout (first layouts)]
          (link-forms (rest layouts) names code-address data-address
                      (link-code (first layout) (second layout) (nth layout 4) names
                                 code-address data-address tail)))
        tail)))

; The code of the assembly, as a bytevector, with its references filled in, for code and data loaded
; at these addresses.
(def link
  (fn [assembly code-address data-address]
    (let [layouts (first assembly)
          names (nth (first layouts) 5)]
      (bytes (link-forms layouts names code-address data-address nil)))))
