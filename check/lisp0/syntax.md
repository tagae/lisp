Source text
===========

Anywhere in a source file, comments and strings included, a byte is printable ASCII (32–126), a tab,
a line feed or a carriage return. Any other byte is an error. That rules out the other control
characters, NUL and DEL, which could otherwise hide in a string or a comment. The blanks are the
space, the tab, the line feed and the carriage return. A comment runs from `;` to the next line
feed, so a carriage return alone does not end it.

```lisp
'(a;)
  )                             ; => (a)
'   ; a comment before the datum
 a                              ; => a
```


Symbols
-------

A symbol contains only letters, digits and `- ? ! * + / < > = .`, and does not start like an integer
(see [Integers](#integers)). Besides these, the reader accepts `(`, `)`, `[`, `]`, `'`, `"` and `;`.
These and the blanks end a symbol, so `a'b` reads as the symbol `a`, a quote and the symbol `b`.
Every other ASCII punctuation character is rejected outside strings and comments (see
[Errors](errors.md)). That reserves `{ } : # @ ^ ~ & % $ | \ _`, the backquote and the comma, so the
later languages can give them a meaning without changing any Lisp-0 program.

```lisp
(map symbol-name '(foo-bar? *x* a/b <= x.y A1 + - -x +x +-1 ...))
; => ("foo-bar?" "*x*" "a/b" "<=" "x.y" "A1" "+" "-" "-x" "+x" "+-1" "...")

(map symbol-name '(nils ni NIL))    ; => ("nils" "ni" "NIL")
(identical? 'a 'a)                  ; => t

'(a'b a(b)c a"b")                   ; => (a (quote b) a (b) c a "b")
'(12'a 12(b))                       ; => (12 (quote a) 12 (b))
```


Lists and quotes
----------------

```lisp
'(a b c)                    ; => (a b c)
'(a (b c) () d)             ; => (a (b c) nil d)
'(nil (nil) 'nil)           ; => (nil (nil) (quote nil))
''a                         ; => (quote a)
'(a 'b)                     ; => (a (quote b))
```


Integers
--------

An integer is an optional sign, `+` or `-`, and then decimal digits or, after `0x` in lower case,
hexadecimal digits in either case. A word that starts like an integer, with an optional sign and
then a digit, must be one: `1+` and `1.5` are errors, not symbols. A literal that does not fit a
fixnum is an error.

```lisp
'(0 7 -7 +7 0x1f)                   ; => (0 7 -7 7 31)
'(007 -0 0x1F 0xaB -0x10 +0x10)     ; => (7 0 31 171 -16 16)

'(0xFFFFFFFFFFFFFFF -0x1000000000000000 000000000000000000000000000000001)
; => (1152921504606846975 -1152921504606846976 1)
```


Strings
-------

A string holds any byte that a source can, a raw line feed or tab included, except `"` and `\`,
which are written as escapes: `\n`, `\\` and `\"` are the only ones. A string with another byte in
0–127 is built from a bytevector with `bytes->string`.

```lisp
(string-length "a ( ) ' ; c")       ; => 11
'("a""b")                           ; => ("a" "b")
(string-length "\"\\\n")            ; => 3
(string-onto "\"\\\n" 3 nil)        ; => (34 92 10)
(string-onto "\\n" 2 nil)           ; => (92 110)
```
