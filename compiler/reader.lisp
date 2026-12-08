; The compiler's reader: the forms of a source, as lists, symbols, integers and strings.
;
; Anywhere in a source, comments and strings included, a byte is printable ASCII, a tab, a line feed
; or a carriage return. A comment runs from `;` to the next line feed. A symbol is a run of letters,
; digits and - ? ! * + / < > = . and any other punctuation is an error outside strings and comments.
; A word that starts like an integer, with an optional sign and then a digit, must be one: decimal,
; or hexadecimal after `0x`, and within a fixnum. A string has the escapes \n, \\ and \" and no
; other backslash. `'x` is `(quote x)`, and the word `nil` is the value `nil`, not a symbol.
;
; The first error in a source is the one reported.

; An error in the program being compiled: the same line and exit status that running it would give.
(def compile-error
  (fn (status message)
    (do (print-error "error: ")
        (print-error message)
        (print-error "\n")
        (exit status))))

(def unbalanced (fn () (compile-error 16 "unbalanced form")))

; Fails unless the byte is allowed in a source.
(def check-source-byte
  (fn (byte)
    (cond ((< 127 byte) (compile-error 10 "non-ASCII byte"))
          ((and (>= byte 32) (<= byte 126)) nil)
          ((or (identical? byte 9) (identical? byte 10) (identical? byte 13)) nil)
          (t (compile-error 11 "bad character")))))

; A reader is a vector of the source and of the position in it.

; The byte at the position, or `nil` at the end.
(def peek
  (fn (reader)
    (let ((source (vector-get reader 0))
          (at (vector-get reader 1)))
      (if (< at (bytes-length source)) (bytes-get source at)))))
(def advance!
  (fn (reader) (vector-set! reader 1 (+ (vector-get reader 1) 1))))

(def skip-blanks!
  (fn (reader)
    (let ((byte (peek reader)))
      (cond ((or (identical? byte 32) (identical? byte 9) (identical? byte 10)
                 (identical? byte 13))
             (do (advance! reader) (skip-blanks! reader)))
            ((identical? byte 59) (skip-comment! reader))))))
(def skip-comment!
  (fn (reader)
    (let ((byte (peek reader)))
      (if (or (not byte) (identical? byte 10))
          (skip-blanks! reader)
          (do (check-source-byte byte)
              (advance! reader)
              (skip-comment! reader))))))

; The forms up to `end`, which is the byte `)` or, at top level, the end of the source: `nil`.
(def read-sequence
  (fn (reader end forms)
    (do (skip-blanks! reader)
        (let ((byte (peek reader)))
          (cond ((identical? byte end)
                 (do (if end (advance! reader))
                     (reverse forms)))
                ((or (not byte) (identical? byte 41)) (unbalanced))
                (t (read-sequence reader end (pair (read-form reader) forms))))))))

(def read-quoted
  (fn (reader)
    (do (skip-blanks! reader)
        (if (not (peek reader)) (unbalanced))
        (pair 'quote (pair (read-form reader) nil)))))

(def escape-value
  (fn (byte)
    (cond ((identical? byte 110) 10)
          ((or (identical? byte 92) (identical? byte 34)) byte)
          (t (compile-error 12 "bad escape")))))

; The byte of a string at the position, which must be there.
(def string-source-byte
  (fn (reader)
    (let ((byte (peek reader)))
      (do (if (not byte) (compile-error 13 "unterminated string"))
          (check-source-byte byte)
          byte))))

(def read-string
  (fn (reader text)
    (let ((byte (string-source-byte reader)))
      (cond ((identical? byte 34)
             (do (advance! reader)
                 (buffer->string text)))
            ((identical? byte 92)
             (do (advance! reader)
                 (buffer-push! text (escape-value (string-source-byte reader)))
                 (advance! reader)
                 (read-string reader text)))
            (t (do (buffer-push! text byte)
                   (advance! reader)
                   (read-string reader text)))))))

(def digit-byte? (fn (byte) (and (>= byte 48) (<= byte 57))))

(def symbol-punctuation '(45 63 33 42 43 47 60 62 61 46))
(def symbol-byte?
  (fn (byte)
    (or (and (>= byte 97) (<= byte 122))
        (and (>= byte 65) (<= byte 90))
        (digit-byte? byte)
        (member? byte symbol-punctuation))))

(def scan-word
  (fn (reader word)
    (let ((byte (peek reader)))
      (if (and byte (symbol-byte? byte))
          (do (buffer-push! word byte)
              (advance! reader)
              (scan-word reader word))
          (buffer->string word)))))

(def sign-byte? (fn (byte) (or (identical? byte 43) (identical? byte 45))))

(def looks-like-integer?
  (fn (word)
    (or (digit-byte? (string-byte word 0))
        (and (sign-byte? (string-byte word 0))
             (< 1 (string-length word))
             (digit-byte? (string-byte word 1))))))

; The value of a digit up to base 16, or `nil`.
(def digit-value
  (fn (byte)
    (cond ((digit-byte? byte) (- byte 48))
          ((and (>= byte 97) (<= byte 102)) (- byte 87))
          ((and (>= byte 65) (<= byte 70)) (- byte 55)))))

(def smallest-fixnum -1152921504606846976)

; The digits from `at` on, accumulated below zero, where there is room for one more number than
; above it. Gives `nil` when out of range, and reads on, since a malformed integer wins over that.
; (`and` gives its last operand, so a total that stays in range is the new total.)
(def parse-digits
  (fn (word at base total)
    (if (< at (string-length word))
        (let ((digit (digit-value (string-byte word at))))
          (do (if (or (not digit) (>= digit base)) (compile-error 14 "bad integer"))
              (parse-digits word
                            (+ at 1)
                            base
                            (and total
                                 (not (< total (quotient (+ smallest-fixnum digit) base)))
                                 (- (* total base) digit)))))
        total)))

(def hexadecimal-at?
  (fn (word at)
    (and (< (+ at 1) (string-length word))
         (identical? (string-byte word at) 48)
         (identical? (string-byte word (+ at 1)) 120))))

(def parse-integer
  (fn (word)
    (let ((start (if (sign-byte? (string-byte word 0)) 1 0))
          (negative (identical? (string-byte word 0) 45)))
      (let ((hexadecimal (hexadecimal-at? word start)))
        (let ((at (if hexadecimal (+ start 2) start)))
          (do (if (identical? at (string-length word)) (compile-error 14 "bad integer"))
              (let ((total (parse-digits word at (if hexadecimal 16 10) 0)))
                (do (if (or (not total)
                            (and (not negative) (identical? total smallest-fixnum)))
                        (compile-error 15 "integer out of range"))
                    (if negative total (- 0 total))))))))))

(def read-word
  (fn (reader)
    (let ((word (scan-word reader (buffer))))
      (cond ((looks-like-integer? word) (parse-integer word))
            ((string=? word "nil") nil)
            (t (symbol word))))))

; The form at the position, which is neither a blank, a comment nor the end.
(def read-form
  (fn (reader)
    (let ((byte (peek reader)))
      (cond ((identical? byte 40) (do (advance! reader) (read-sequence reader 41 nil)))
            ((identical? byte 39) (do (advance! reader) (read-quoted reader)))
            ((identical? byte 34) (do (advance! reader) (read-string reader (buffer))))
            ((identical? byte 41) (unbalanced))
            ((symbol-byte? byte) (read-word reader))
            ((< 127 byte) (compile-error 10 "non-ASCII byte"))
            (t (compile-error 11 "bad character"))))))

; The list of the forms of the source, a bytevector.
(def read-source
  (fn (source)
    (let ((reader (vector 2)))
      (do (vector-set! reader 0 source)
          (vector-set! reader 1 0)
          (read-sequence reader nil nil)))))
