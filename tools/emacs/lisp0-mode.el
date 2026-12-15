;;; lisp0-mode.el --- Major mode for Lisp-0  -*- lexical-binding: t -*-

;; Package-Requires: ((emacs "29.1") (paredit "0"))

;;; Commentary:

;; Lisp-0 is the language that the compiler in compiler/ is written in. This mode derives from
;; `lisp-data-mode' and follows the syntax of interpreter/lexer.h, which is stricter than any other
;; Lisp's: it flags what the lexer rejects (see "Lexical errors" below). It indents as the sources
;; do, and leaves single-semicolon comments, which are the only kind there is, with the code.
;;
;; Structural editing is paredit's, which the mode turns on, with comments that start with a single
;; semicolon.
;;
;; Emacs gives `.lisp' to Common Lisp, so the mode maps no file by itself. To use it for the files
;; of a checkout, add this to the init file:
;;
;;   (add-to-list 'load-path "/path/to/checkout/tools/emacs")
;;   (autoload 'lisp0-mode "lisp0-mode" nil t)
;;   (add-to-list 'auto-mode-alist '("/path/to/checkout/.*\\.lisp\\'" . lisp0-mode))

;;; Code:

(require 'lisp-mode)
(require 'paredit)


;;; Names

;; These follow compiler/check.lisp: `special-forms', `inline-primitives', `runtime-primitives' and
;; `compile-only-primitives'.

(defconst lisp0-special-forms
  '("quote" "if" "fn" "def" "let" "cond" "and" "or")
  "The special forms of Lisp-0.")

(defconst lisp0-primitives
  '("pair" "first" "rest" "pair?"
    "identical?" "symbol?" "integer?"
    "+" "-" "*" "quotient" "<"
    "bit-and" "bit-or" "shift-left" "shift-right"
    "string-length" "string-byte" "bytes->string"
    "bytes" "bytes-length" "bytes-get" "bytes-set!"
    "array" "array-length" "array-get" "array-set!"
    "symbol" "symbol-name"
    "read-file" "write-file" "write" "arguments" "exit")
  "The primitives of Lisp-0, which the interpreter and compiled code both have.")

(defconst lisp0-compile-only-primitives
  '("syscall" "load-word" "load-byte" "address-of" "make-symbol" "argument-count"
    "argument-vector")
  "The primitives that only compiled code has, for the runtime to be written in.")


;;; Syntax

;; A symbol is letters, digits and `- ? ! * + / < > = .'. Parentheses and brackets pair up, and any
;; other punctuation is an error outside strings and comments, so it is plain punctuation here, and
;; `lisp0-font-lock-keywords' flags it. A comment runs from `;' to a line feed. The only escapes are
;; in strings, where `\' quotes the next character.
(defvar lisp0-mode-syntax-table
  (let ((table (make-syntax-table)))
    (modify-syntax-entry ?\s " " table)
    (modify-syntax-entry ?\t " " table)
    (modify-syntax-entry ?\r " " table)
    (modify-syntax-entry ?\n ">" table)
    (modify-syntax-entry ?\; "<" table)
    (modify-syntax-entry ?\" "\"" table)
    (modify-syntax-entry ?\\ "\\" table)
    (modify-syntax-entry ?\( "()" table)
    (modify-syntax-entry ?\) ")(" table)
    (modify-syntax-entry ?\[ "(]" table)
    (modify-syntax-entry ?\] ")[" table)
    (modify-syntax-entry ?' "'" table)
    (dolist (char (string-to-list "-?!*+/<>=."))
      (modify-syntax-entry char "_" table))
    (dolist (char (string-to-list "{}:#@^~&%$|_`,"))
      (modify-syntax-entry char "." table))
    table)
  "Syntax table of `lisp0-mode'.")


;;; Font lock

(defun lisp0--match-escape (limit)
  "Move to the next escape inside a string, before LIMIT, and match it."
  (let (found)
    (while (and (not found)
                (re-search-forward "\\\\\\(?:.\\|\n\\)?" limit t))
      ;; `syntax-ppss' leaves point where it parsed to.
      (setq found (save-excursion
                    (save-match-data (nth 3 (syntax-ppss (match-beginning 0)))))))
    found))

(defun lisp0--escape-face ()
  "The face of the escape that `lisp0--match-escape' matched."
  (if (member (match-string 0) '("\\n" "\\\\" "\\\""))
      'font-lock-escape-face
    'font-lock-warning-face))

(defconst lisp0-font-lock-keywords
  `(;; The names that a `def' gives. A function is a `def' of an `fn'.
    ("(def[ \t\n]+\\(\\(?:\\sw\\|\\s_\\)+\\)[ \t\n]+(fn\\_>" 1 'font-lock-function-name-face)
    ("(def[ \t\n]+\\(\\(?:\\sw\\|\\s_\\)+\\)" 1 'font-lock-variable-name-face)
    (,(regexp-opt lisp0-special-forms 'symbols) . 'font-lock-keyword-face)
    (,(regexp-opt (append lisp0-primitives lisp0-compile-only-primitives) 'symbols)
     . 'font-lock-builtin-face)
    (,(regexp-opt '("t" "nil") 'symbols) . 'font-lock-constant-face)
    ("\\_<[-+]?\\(?:0x[[:xdigit:]]+\\|[0-9]+\\)\\_>" . 'font-lock-number-face)
    (lisp0--match-escape 0 (lisp0--escape-face) t)
    ;; Lexical errors. A byte that is no printable ASCII, a tab, a line feed or a carriage return
    ;; is an error wherever it is. The rest are errors in code only, which is why they do not
    ;; override what strings and comments have: punctuation that Lisp-0 does not have, and a word
    ;; that starts like an integer but is not one, such as `1+', `1.5' and `0X10'.
    ("[^\t\n\r -~]" 0 'font-lock-warning-face t)
    ("[{}:#@^~&%$|\\_`,]" . 'font-lock-warning-face)
    ("\\_<[-+]?[0-9]\\(?:\\sw\\|\\s_\\)*\\_>" . 'font-lock-warning-face))
  "Font lock keywords of `lisp0-mode'.")


;;; Indentation

;; The operands of a call line up under the first one. There are four exceptions, in which the
;; indentation is not that of Lisp in general:
;;
;; - `def', `fn' and `let' have a first operand (a name, the parameters, the bindings) that stands
;;   apart from the body that follows it, which is indented by 2.
;; - When the operator is alone on its line, the operands are indented by 2 from the parenthesis.
;; - The elements of a quoted list line up under the first one, since it is data and not a call.
;; - What is between brackets lines up under the first one too.

(defun lisp0-indent-function (indent-point state)
  "The indentation of the line at INDENT-POINT, where STATE is its parse state.
This is the `lisp-indent-function' of `lisp0-mode'.  It gives nil where the
operands line up under the first one, as in Lisp in general."
  (let ((normal-indent (current-column))
        (open (elt state 1)))
    (goto-char (1+ open))
    (cond ((or (eq (char-before open) ?') (eq (char-after open) ?\[))
           (current-column))
          ((looking-at "\\(?:def\\|fn\\|let\\)\\_>")
           (lisp-indent-specform 1 state indent-point normal-indent))
          ((and (looking-at "\\sw\\|\\s_")
                (progn (forward-sexp 1)
                       (parse-partial-sexp (point) indent-point 1 t)
                       (>= (point) indent-point)))
           (+ (save-excursion (goto-char open) (current-column)) lisp-body-indent)))))

;; `lisp-indent-line' leaves a comment that is alone on its line at `comment-column' when it has
;; one semicolon, which is how the sources write every comment. Here it goes with the code around.
(defun lisp0-comment-indent ()
  "The column for the comment at point.
A comment alone on its line goes with the code around it, any other at
`comment-column'."
  (if (save-excursion (skip-chars-backward " \t") (bolp))
      (save-excursion
        (beginning-of-line)
        (let ((indent (calculate-lisp-indent (lisp-ppss))))
          (if (consp indent) (car indent) indent)))
    (comment-indent-default)))


;;; The mode

(defconst lisp0-imenu-expression
  '(("Definitions" "^(def[ \t\n]+\\(\\(?:\\sw\\|\\s_\\)+\\)" 1))
  "The `imenu-generic-expression' of `lisp0-mode'.")

;;;###autoload
(define-derived-mode lisp0-mode lisp-data-mode "Lisp-0"
  "Major mode for Lisp-0.

\\{lisp0-mode-map}"
  :syntax-table lisp0-mode-syntax-table
  (setq-local lisp-indent-function #'lisp0-indent-function
              comment-indent-function #'lisp0-comment-indent
              comment-add 0
              indent-tabs-mode nil
              fill-column 100
              font-lock-defaults '(lisp0-font-lock-keywords)
              font-lock-multiline t
              imenu-generic-expression lisp0-imenu-expression
              paredit-comment-prefix-toplevel "; "
              paredit-comment-prefix-code "; "
              paredit-comment-prefix-margin "; ")
  (paredit-mode 1))

(provide 'lisp0-mode)

;;; lisp0-mode.el ends here
