; What the compiler rejects in a program before it generates anything: special forms of the wrong
; shape, reserved names used as variables and second definitions. What passes is well formed, which
; the code generator relies on.
;
; The names of the special forms and of the compile-only primitives, `set!`, `t` and `nil` are
; reserved. A `def` is a top-level form and nothing else.

(def special-forms '(quote if fn def let cond and or))

; The primitives that the code generator emits inline, each with its number of operands.
(def inline-primitives
  '((pair 2) (first 1) (rest 1) (pair? 1)
    (identical? 2) (symbol? 1) (integer? 1)
    (+ 2) (- 2) (* 2) (quotient 2) (< 2)
    (bit-and 2) (bit-or 2) (shift-left 2) (shift-right 2)
    (string-length 1) (string-byte 2) (bytes->string 2)
    (bytes 1) (bytes-length 1) (bytes-get 2) (bytes-set! 3)
    (array 1) (array-length 1) (array-get 2) (array-set! 3)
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
  (fn [name entries]
    (cond ((not entries) nil)
          ((identical? name (first (first entries))) (first entries))
          (t (entry-of name (rest entries))))))

; `set!` has no meaning in Lisp-0, and is kept for the later languages.
(def reserved?
  (fn [name]
    (or (member? name special-forms)
        (entry-of name compile-only-primitives)
        (identical? name 'set!)
        (identical? name 't))))

(def malformed (fn [] (compile-error 17 "malformed special form")))
(def reserved-name (fn [] (compile-error 18 "reserved name")))

; Fails unless the list has from `least` to `most` elements. `most` may be `nil`, for no limit.
(def check-count
  (fn [list least most]
    (let ((count (length list)))
      (if (or (< count least) (and most (< most count))) (malformed)))))

(def check-list
  (fn [x]
    (if (and x (not (pair? x))) (malformed))))

; Fails unless x can name a variable.
(def check-name
  (fn [x]
    (cond ((not x) (reserved-name))
          ((not (symbol? x)) (malformed))
          ((reserved? x) (reserved-name)))))

(def check-all
  (fn [expressions]
    (cond (expressions
           (check-expression (first expressions))
           (check-all (rest expressions))))))

(def check-parameters
  (fn [parameters seen]
    (cond (parameters
           (check-name (first parameters))
           (if (member? (first parameters) seen) (malformed))
           (check-parameters (rest parameters) (pair (first parameters) seen))))))

; The parameters are names between brackets, or a name, which takes all the arguments as a list. The
; body is one expression or more.
(def check-function
  (fn [operands]
    (let ((parameters (first operands)))
      (check-count operands 2 nil)
      (cond ((symbol? parameters) (check-name parameters))
            ((bracketed? parameters) (check-parameters (rest parameters) nil))
            (t (malformed)))
      (check-all (rest operands)))))

; The bindings and their values, in the order of the source. `names` are those of the bindings
; before them.
(def check-bindings
  (fn [bindings names]
    (if bindings
        (let ((binding (first bindings)))
          (check-list binding)
          (check-count binding 2 2)
          (check-name (first binding))
          (if (member? (first binding) names) (malformed))
          (check-expression (second binding))
          (check-bindings (rest bindings) (pair (first binding) names))))))

(def check-let
  (fn [operands]
    (check-count operands 2 nil)
    (check-list (first operands))
    (check-bindings (first operands) nil)
    (check-all (rest operands))))

; A clause is a test and one expression or more.
(def check-clauses
  (fn [clauses]
    (cond (clauses
           (check-list (first clauses))
           (check-count (first clauses) 2 nil)
           (check-all (first clauses))
           (check-clauses (rest clauses))))))

(def check-call
  (fn [form]
    (let ((entry (entry-of (first form) compile-only-primitives)))
      (cond (entry
             (check-count (rest form) (second entry) (second entry))
             (check-all (rest form)))
            (t (check-all form))))))

; Brackets have no meaning in a datum, nor as an expression: there, they are left for the vectors of
; the later languages.
(def check-datum
  (fn [x]
    (cond ((bracketed? x) (malformed))
          ((pair? x)
           (check-datum (first x))
           (check-datum (rest x))))))

(def check-form
  (fn [form]
    (let ((head (first form))
          (operands (rest form)))
      (cond ((identical? head bracket) (malformed))
            ((identical? head 'quote)
             (check-count operands 1 1)
             (check-datum (first operands)))
            ((identical? head 'if)
             (check-count operands 2 3)
             (check-all operands))
            ((identical? head 'fn) (check-function operands))
            ((identical? head 'def) (malformed))
            ((or (identical? head 'and) (identical? head 'or)) (check-all operands))
            ((identical? head 'let) (check-let operands))
            ((identical? head 'cond) (check-clauses operands))
            (t (check-call form))))))

(def check-expression
  (fn [x]
    (cond ((symbol? x) (if (and (reserved? x) (not (identical? x 't))) (reserved-name)))
          ((pair? x) (check-form x)))))

; `defined` is a list of the names of the globals that have a definition. Gives it with the name of
; this one in front.
(def check-definition
  (fn [operands defined]
    (check-count operands 2 2)
    (check-name (first operands))
    (if (member? (first operands) defined)
        (compile-error 19 "already defined"))
    (check-expression (second operands))
    (pair (first operands) defined)))

(def check-top-level
  (fn [forms defined]
    (if forms
        (let ((form (first forms)))
          (cond ((and (pair? form) (identical? (first form) 'def))
                 (check-top-level (rest forms) (check-definition (rest form) defined)))
                (t (check-expression form)
                   (check-top-level (rest forms) defined)))))))

; Fails at the first thing wrong in the forms of a program, in their order.
(def check-program
  (fn [forms] (check-top-level forms (map first inline-primitives))))
