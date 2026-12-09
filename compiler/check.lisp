; What the compiler rejects in a program before it generates anything: special forms of the wrong
; shape, reserved names used as variables and second definitions. What passes is well formed, which
; the code generator relies on.
;
; The names of the special forms and of the compile-only primitives, `set!`, `t` and `nil` are
; reserved. A `def` is a top-level form and nothing else.

(def special-forms '(quote if fn def do let cond and or))

; The primitives that the code generator emits inline, each with its number of operands.
(def inline-primitives
  '((pair 2) (first 1) (rest 1) (pair? 1)
    (identical? 2) (symbol? 1) (integer? 1)
    (+ 2) (- 2) (* 2) (quotient 2) (remainder 2) (< 2)
    (bit-and 2) (bit-or 2) (shift-left 2) (shift-right 2)
    (string-length 1) (string-byte 2) (bytes->string 2)
    (bytes 1) (bytes-length 1) (bytes-get 2) (bytes-set! 3)
    (vector 1) (vector-length 1) (vector-get 2) (vector-set! 3)
    (symbol-name 1)))

; The primitives that the runtime defines as functions. It defines each once, like any global, so
; that a program's definition of one is a second definition.
(def runtime-primitives '(symbol read-file write-file write arguments exit))

; The primitives that only compiled code has, for the runtime to be written in.
(def compile-only-primitives
  '((syscall 7) (load-word 1) (load-byte 1) (address-of 1) (make-symbol 1)
    (argument-count 0) (argument-vector 0)))

; The entry of the name in a list of (name arity), or `nil`.
(def entry-of
  (fn (name entries)
    (cond ((not entries) nil)
          ((identical? name (first (first entries))) (first entries))
          (t (entry-of name (rest entries))))))

; `set!` has no meaning in Lisp-0, and is kept for the later languages.
(def reserved?
  (fn (name)
    (or (member? name special-forms)
        (entry-of name compile-only-primitives)
        (identical? name 'set!)
        (identical? name 't))))

(def malformed (fn () (compile-error 17 "malformed special form")))
(def reserved-name (fn () (compile-error 18 "reserved name")))

; Fails unless the list has from `least` to `most` elements. `most` may be `nil`, for no limit.
(def check-count
  (fn (list least most)
    (let ((count (length list)))
      (if (or (< count least) (and most (< most count))) (malformed)))))

(def check-list
  (fn (x)
    (if (and x (not (pair? x))) (malformed))))

; Fails unless x can name a variable.
(def check-name
  (fn (x)
    (cond ((not x) (reserved-name))
          ((not (symbol? x)) (malformed))
          ((reserved? x) (reserved-name)))))

(def check-all
  (fn (expressions locals)
    (if expressions
        (do (check-expression (first expressions) locals)
            (check-all (rest expressions) locals)))))

(def check-parameters
  (fn (parameters seen)
    (if parameters
        (do (check-name (first parameters))
            (if (member? (first parameters) seen) (malformed))
            (check-parameters (rest parameters) (pair (first parameters) seen))))))

; The names that the parameters of a `fn` bind. They are a list of names, or a name, which takes all
; the arguments as a list.
(def parameter-list
  (fn (parameters) (if (symbol? parameters) (list parameters) parameters)))

(def check-function
  (fn (operands locals)
    (let ((parameters (first operands)))
      (do (check-count operands 2 2)
          (if (symbol? parameters)
              (check-name parameters)
              (do (check-list parameters)
                  (check-parameters parameters nil)))
          (check-expression (second operands) (append (parameter-list parameters) locals))))))

; The names of the bindings, whose values are checked on the way, in the order of the source.
(def check-bindings
  (fn (bindings locals names)
    (if bindings
        (let ((binding (first bindings)))
          (do (check-list binding)
              (check-count binding 2 2)
              (check-name (first binding))
              (if (member? (first binding) names) (malformed))
              (check-expression (second binding) locals)
              (check-bindings (rest bindings) locals (pair (first binding) names))))
        names)))

(def check-let
  (fn (operands locals)
    (do (check-count operands 2 2)
        (check-list (first operands))
        (check-expression (second operands)
                          (append (check-bindings (first operands) locals nil) locals)))))

; A clause is a test and an expression.
(def check-clauses
  (fn (clauses locals)
    (if clauses
        (do (check-list (first clauses))
            (check-count (first clauses) 2 2)
            (check-all (first clauses) locals)
            (check-clauses (rest clauses) locals)))))

(def check-call
  (fn (form locals)
    (let ((entry (entry-of (first form) compile-only-primitives)))
      (if entry
          (do (check-count (rest form) (second entry) (second entry))
              (check-all (rest form) locals))
          (check-all form locals)))))

(def check-form
  (fn (form locals)
    (let ((head (first form))
          (operands (rest form)))
      (cond ((identical? head 'quote) (check-count operands 1 1))
            ((identical? head 'if)
             (do (check-count operands 2 3)
                 (check-all operands locals)))
            ((identical? head 'fn) (check-function operands locals))
            ((identical? head 'def) (malformed))
            ((or (identical? head 'do) (identical? head 'and) (identical? head 'or))
             (check-all operands locals))
            ((identical? head 'let) (check-let operands locals))
            ((identical? head 'cond) (check-clauses operands locals))
            (t (check-call form locals))))))

(def check-expression
  (fn (x locals)
    (cond ((symbol? x) (if (and (reserved? x) (not (identical? x 't))) (reserved-name)))
          ((pair? x) (check-form x locals)))))

; `defined` is a table of the names of the globals that have a definition.
(def check-definition
  (fn (operands defined)
    (do (check-count operands 2 2)
        (check-name (first operands))
        (if (table-get defined (symbol-name (first operands)))
            (compile-error 19 "already defined"))
        (table-set! defined (symbol-name (first operands)) t)
        (check-expression (second operands) nil))))

(def check-top-level
  (fn (forms defined)
    (if forms
        (let ((form (first forms)))
          (do (if (and (pair? form) (identical? (first form) 'def))
                  (check-definition (rest form) defined)
                  (check-expression form nil))
              (check-top-level (rest forms) defined))))))

(def define-all!
  (fn (defined entries)
    (if entries
        (do (table-set! defined (symbol-name (first (first entries))) t)
            (define-all! defined (rest entries))))))

; Fails at the first thing wrong in the forms of a program, in their order.
(def check-program
  (fn (forms)
    (let ((defined (table)))
      (do (define-all! defined inline-primitives)
          (check-top-level forms defined)))))
