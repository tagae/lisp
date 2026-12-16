; The compiler's reader: the forms of a source, as lists, symbols, integers and strings.
;
; Anywhere in a source, comments and strings included, a byte is printable ASCII, a tab, a line feed
; or a carriage return. A comment runs from `;` to the next line feed. A symbol is a run of letters,
; digits and - ? ! * + / < > = . and any other punctuation is an error outside strings and comments.
; A word that starts like an integer, with an optional sign and then a digit, must be one: decimal,
; or hexadecimal after `0x`, and within a fixnum. A string has the escapes \n, \\ and \" and no
; other backslash. `'x` is `(quote x)`, and the word `nil` is the value `nil`, not a symbol. `[a b]`
; is a list too, with `bracket` in front, so that it is told from `(a b)`.
;
; The first error in a source is the one reported.

; Reading goes through a source, from a position in it. What reads a form gives the form with the
; position after it, as a pair: (form . position).
;
; A source is a pair: its bytes, and the function that an error in them is for, which takes the
; status and the message of the error that running the source would give, and does not return.

(def source-error (fn [source status message] ((rest source) status message)))

(def unbalanced (fn [source] (source-error source 16 "unbalanced form")))
(def bad-character (fn [source] (source-error source 11 "bad character")))
(def bad-integer (fn [source] (source-error source 14 "bad integer")))

; The byte at the position, or `nil` at the end.
(def peek
  (fn [source at]
    (if (< at (bytes-length (first source))) (bytes-get (first source) at))))

; Fails unless the byte is allowed in a source.
(def check-source-byte
  (fn [source byte]
    (cond ((< 127 byte) (source-error source 10 "non-ASCII byte"))
          ((and (>= byte 32) (<= byte 126)) nil)
          ((or (identical? byte 9) (identical? byte 10) (identical? byte 13)) nil)
          (t (bad-character source)))))

; The position of the first byte from `at` on that is neither a blank nor in a comment.
(def skip-blanks
  (fn [source at]
    (let [byte (peek source at)]
      (cond ((or (identical? byte 32) (identical? byte 9) (identical? byte 10)
                 (identical? byte 13))
             (skip-blanks source (+ at 1)))
            ((identical? byte 59) (skip-comment source at))
            (t at)))))
(def skip-comment
  (fn [source at]
    (let [byte (peek source at)]
      (cond ((or (not byte) (identical? byte 10)) (skip-blanks source at))
            (t (check-source-byte source byte)
               (skip-comment source (+ at 1)))))))

(def closing-byte? (fn [byte] (or (identical? byte 41) (identical? byte 93))))

; The forms up to `end`, which is the byte `)` or `]` or, at top level, the end of the source:
; `nil`.
(def read-sequence
  (fn [source at end forms]
    (let [next (skip-blanks source at)
          byte (peek source next)]
      (cond ((identical? byte end) (pair (reverse forms) (if end (+ next 1) next)))
            ((or (not byte) (closing-byte? byte)) (unbalanced source))
            (t (let [read (read-form source next)]
                 (read-sequence source (rest read) end (pair (first read) forms))))))))

; What is in front of the forms between brackets: a symbol that no source has, since no word has a
; `[` in it.
(def bracket (symbol "["))
(def bracketed? (fn [x] (and (pair? x) (identical? (first x) bracket))))

(def read-bracketed
  (fn [source at]
    (let [read (read-sequence source at 93 nil)]
      (pair (pair bracket (first read)) (rest read)))))

(def read-quoted
  (fn [source at]
    (let [next (skip-blanks source at)]
      (if (not (peek source next)) (unbalanced source))
      (let [read (read-form source next)]
        (pair (list 'quote (first read)) (rest read))))))

(def escape-value
  (fn [source byte]
    (cond ((identical? byte 110) 10)
          ((or (identical? byte 92) (identical? byte 34)) byte)
          (t (source-error source 12 "bad escape")))))

; The byte of a string at the position, which must be there.
(def string-source-byte
  (fn [source at]
    (let [byte (peek source at)]
      (if (not byte) (source-error source 13 "unterminated string"))
      (check-source-byte source byte)
      byte)))

; The rest of a string, whose bytes so far are in `text`.
(def read-string
  (fn [source at text]
    (let [byte (string-source-byte source at)]
      (cond ((identical? byte 34) (pair (buffer->string text) (+ at 1)))
            ((identical? byte 92)
             (buffer-push! text (escape-value source (string-source-byte source (+ at 1))))
             (read-string source (+ at 2) text))
            (t (buffer-push! text byte)
               (read-string source (+ at 1) text))))))

(def digit-byte? (fn [byte] (and (>= byte 48) (<= byte 57))))

(def symbol-punctuation '(45 63 33 42 43 47 60 62 61 46))
(def symbol-byte?
  (fn [byte]
    (or (and (>= byte 97) (<= byte 122))
        (and (>= byte 65) (<= byte 90))
        (digit-byte? byte)
        (member? byte symbol-punctuation))))

; The rest of a word, whose bytes so far are in `word`.
(def scan-word
  (fn [source at word]
    (let [byte (peek source at)]
      (cond ((and byte (symbol-byte? byte))
             (buffer-push! word byte)
             (scan-word source (+ at 1) word))
            (t (pair (buffer->string word) at))))))

(def sign-byte? (fn [byte] (or (identical? byte 43) (identical? byte 45))))

(def looks-like-integer?
  (fn [word]
    (or (digit-byte? (string-byte word 0))
        (and (sign-byte? (string-byte word 0))
             (< 1 (string-length word))
             (digit-byte? (string-byte word 1))))))

; The value of a digit up to base 16, or `nil`.
(def digit-value
  (fn [byte]
    (cond ((digit-byte? byte) (- byte 48))
          ((and (>= byte 97) (<= byte 102)) (- byte 87))
          ((and (>= byte 65) (<= byte 70)) (- byte 55)))))

(def smallest-fixnum -1152921504606846976)

; The digits from `at` on, accumulated below zero, where there is room for one more number than
; above it. Gives `nil` when out of range, and reads on, since a malformed integer wins over that.
; (`and` gives its last operand, so a total that stays in range is the new total.)
(def parse-digits
  (fn [source word at base total]
    (if (< at (string-length word))
        (let [digit (digit-value (string-byte word at))]
          (if (or (not digit) (>= digit base)) (bad-integer source))
          (parse-digits source
                        word
                        (+ at 1)
                        base
                        (and total
                             (not (< total (quotient (+ smallest-fixnum digit) base)))
                             (- (* total base) digit))))
        total)))

(def hexadecimal-at?
  (fn [word at]
    (and (< (+ at 1) (string-length word))
         (identical? (string-byte word at) 48)
         (identical? (string-byte word (+ at 1)) 120))))

; The integer that the word is, which is from the source.
(def parse-integer
  (fn [source word]
    (let [start (if (sign-byte? (string-byte word 0)) 1 0)
          negative (identical? (string-byte word 0) 45)
          hexadecimal (hexadecimal-at? word start)
          at (if hexadecimal (+ start 2) start)]
      (if (identical? at (string-length word)) (bad-integer source))
      (let [total (parse-digits source word at (if hexadecimal 16 10) 0)]
        (if (or (not total)
                (and (not negative) (identical? total smallest-fixnum)))
            (source-error source 15 "integer out of range"))
        (if negative total (- 0 total))))))

(def read-word
  (fn [source at]
    (let [scanned (scan-word source at (buffer))
          word (first scanned)]
      (pair (cond ((looks-like-integer? word) (parse-integer source word))
                  ((string=? word "nil") nil)
                  (t (symbol word)))
            (rest scanned)))))

; The form at the position, which is neither a blank, a comment nor the end.
(def read-form
  (fn [source at]
    (let [byte (peek source at)]
      (cond ((identical? byte 40) (read-sequence source (+ at 1) 41 nil))
            ((identical? byte 91) (read-bracketed source (+ at 1)))
            ((identical? byte 39) (read-quoted source (+ at 1)))
            ((identical? byte 34) (read-string source (+ at 1) (buffer)))
            ((closing-byte? byte) (unbalanced source))
            ((symbol-byte? byte) (read-word source at))
            ((< 127 byte) (source-error source 10 "non-ASCII byte"))
            (t (bad-character source))))))

; The list of the forms in the bytes of a source. `fail` is what an error in them is for.
(def read-source (fn [bytes fail] (first (read-sequence (pair bytes fail) 0 nil nil))))
