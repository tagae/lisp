; The code generator: a straight walk of checked forms that gives the ARM64 code of each, as a
; fragment (see ../assembler.lisp). No intermediate representation, nothing is optimized, and
; nothing changes as it goes.
;
; Registers:
;
;   x0       the value of the expression just evaluated
;   x25      the function being run, for what it captured
;   x26 x27  the end of the usable heap, and the next free byte of it
;   x28      the stack pointer of Lisp code, which grows down
;   x29      the frame pointer: the stack pointer once a function is set up
;   x30      the return address
;
; x18 is not used, being the system's on macOS, and `sp` stays where the system put it: it is not
; the stack of Lisp code, so a push needs no alignment and a signal has room whatever Lisp does.
;
; A call pushes the function and then each argument, puts the function in x0 and the number of
; arguments in x1, and calls the code of the function. The callee pops the arguments and the
; function on its return, so that a tail call can leave another number of them. Seen from x29, with
; N parameters:
;
;   [x29 - 8k]            the k-th word that the body has pushed, from 1: `let` bindings, and the
;                         operands waiting for their call
;   [x29 + 0]             the caller's x25
;   [x29 + 8]             the caller's x29
;   [x29 + 16]            the return address
;   [x29 + 24 + 8(N-1-i)] the argument i
;   [x29 + 24 + 8N]       the function
;
; A function is a header of type 5 whose length is the number of captured values, the address of its
; code, and the captured values, which are copies: local variables never change.

; A compiler run compiles one program. Before it generates anything, it gives each global that the
; program defines a slot in the data, by name, here. A global that the program never defines has the
; slot that no definition fills.
(def global-slots (table))
(def unbound-slot (label))
(def truth-slot (label)) ; Holds the symbol `t`.
(def allocate-routine (label))

(def define-slots!
  (fn [forms]
    (cond (forms
           (if (and (pair? (first forms)) (identical? (first (first forms)) 'def))
               (table-set! global-slots (symbol-name (second (first forms))) (label)))
           (define-slots! (rest forms))))))

(def global-slot
  (fn [name] (or (table-get global-slots (symbol-name name)) unbound-slot)))

; Data. What is in the data holds no address: the executable can be loaded anywhere.

; A string object at the label, made here once and for all.
(def string-data
  (fn [place string]
    (let [length (string-length string)]
      (data place
            8
            (binary->bytes (list (little-64 (+ (shift-left length 8) 2))
                                 (padded (string->bytes string) (align-up length 8))))))))

; Common sequences.

(def push (fn [register] (store-moving-first register 28 -8)))
(def pop (fn [register] (load-moving-after register 28 8)))
(def drop
  (fn [count] (if (< 0 count) (add-immediate 28 28 (* 8 count)))))

(def error-label (fn [status] (rest (entry-of status error-labels))))
; The error is far away, so a branch to it goes over an unconditional one.
(def fail-unless
  (fn [condition status]
    (list (skip-if condition)
          (branch (error-label status)))))
(def fail-unless-zero
  (fn [register status]
    (list (skip-if-zero register)
          (branch (error-label status)))))
(def fail-if-zero
  (fn [register status]
    (list (skip-if-not-zero register)
          (branch (error-label status)))))

; Compares the tag of a register with `tag`. Uses x9.
(def compare-tag
  (fn [register tag]
    (list (low-bits 9 register 3)
          (compare-immediate 9 tag))))

; Fails with `status` unless the register holds an object of this type. Uses x9.
(def check-object
  (fn [register type status]
    (list (compare-tag register 3)
          (fail-unless condition-equal status)
          (load-8 9 register -3)
          (compare-immediate 9 type)
          (fail-unless condition-equal status))))

(def halfword (fn [n i] (bit-and (shift-right n (* 16 i)) 0xFFFF)))
(def raw-halfword
  (fn [register n i]
    (if (< 0 (halfword n i)) (movk register (halfword n i) i))))
; Puts a number from 0 to 2^48 - 1 in the register, as it is, with no tag.
(def raw
  (fn [register n]
    (list (movz register (halfword n 0) 0)
          (raw-halfword register n 1)
          (raw-halfword register n 2))))

(def tagged-halfword
  (fn [register bits i]
    (if (< 0 bits) (movk register bits i))))
; Puts the fixnum n in the register: the word is 8n, which is built 16 bits at a time, since it need
; not fit a fixnum itself.
(def constant
  (fn [register n]
    (list (movz register (shift-left (bit-and n 0x1FFF) 3) 0)
          (tagged-halfword register (bit-and (shift-right n 13) 0xFFFF) 1)
          (tagged-halfword register (bit-and (shift-right n 29) 0xFFFF) 2)
          (tagged-halfword register (bit-and (shift-right n 45) 0xFFFF) 3))))

(def put-nil (fn [register] (movz register 2 0)))

; The word of the data that the label names, read and written. Writing uses x9.
(def load-slot
  (fn [register slot]
    (list (address register slot)
          (load register register 0))))
(def store-slot
  (fn [register slot]
    (list (address 9 slot)
          (store register 9 0))))

; Puts a static object in x0, tagged.
(def static
  (fn [place]
    (list (address 0 place)
          (add-immediate 0 0 3))))
(def static-string
  (fn [string]
    (let [place (label)]
      (list (string-data place string)
            (static place)))))

; x0 bytes of heap, a multiple of 8, which the routine returns the address of in x0. It uses x0, x1,
; x2, x9, x10, x16, x17, x19, x20 and x30, but not x21 to x24.
(def allocate (fn [] (call allocate-routine)))

; Makes the pair of x21 and x22 in x0.
(def make-pair
  (fn []
    (list (raw 0 16)
          (allocate)
          (store 21 0 0)
          (store 22 0 8)
          (add-immediate 0 0 1))))

; Return and calls.

; Leaves the function, which has `parameters` parameters, with the value in x0.
(def return-from
  (fn [parameters]
    (list (move 28 29)
          (pop 25)
          (pop 29)
          (pop 30)
          (drop (+ parameters 1))
          (return))))

; `tail` is `nil`, or, for an expression in tail position, the number of parameters of the function
; that it is the end of. What ends an expression in tail position returns.
(def finish (fn [tail] (if tail (return-from tail))))

; With the function and `count` arguments pushed: the function into x0, which must be one.
(def load-function
  (fn [count]
    (list (load 0 28 (* 8 count))
          (check-object 0 5 31))))

(def call-function
  (fn [count]
    (list (load-function count)
          (raw 1 count)
          (load 9 0 5)
          (call-register 9))))

; Copies the words that were pushed last, highest first, to where x10 points downward.
(def slide
  (fn [left]
    (if (>= left 0)
        (list (load 11 28 (* 8 left))
              (store-moving-after 11 10 -8)
              (slide (- left 1))))))

; A call that takes the place of the frame of the function, which has `parameters` parameters: the
; new function and arguments move up over the old ones, and the callee returns to our caller.
(def tail-call
  (fn [count parameters]
    (list (load-function count)
          (load 30 29 16)
          (load 9 29 8)
          (load 25 29 0)
          (add-immediate 10 29 (+ 24 (* 8 parameters)))
          (slide count)
          (add-immediate 28 10 8)
          (move 29 9)
          (raw 1 count)
          (load 9 0 5)
          (jump-register 9))))

; Variables.

; An environment is a list of (name kind . n): a local is `frame`, n words from x29, or `captured`,
; the n-th captured value.
(def binding
  (fn [name kind n] (pair name (pair kind n))))
(def lookup
  (fn [name environment]
    (cond ((not environment) nil)
          ((identical? (first (first environment)) name) (first environment))
          (t (lookup name (rest environment))))))

(def load-frame
  (fn [words]
    (if (>= words -32)
        (load 0 29 (* 8 words))
        (list (subtract-immediate 9 29 (* -8 words))
              (load 0 9 0)))))

(def load-captured
  (fn [index]
    (let [offset (+ 13 (* 8 index))]
      (if (< offset 256)
          (load 0 25 offset)
          (list (add-immediate 9 25 offset)
                (load 0 9 0))))))

(def load-global
  (fn [name]
    (list (load-slot 0 (global-slot name))
          (compare-immediate 0 4)
          (fail-unless condition-not-equal 30))))

(def load-variable
  (fn [name environment]
    (if (identical? name 't)
        (load-slot 0 truth-slot)
        (let [found (lookup name environment)]
          (cond ((not found) (load-global name))
                ((identical? (first (rest found)) 'frame) (load-frame (rest (rest found))))
                (t (load-captured (rest (rest found)))))))))

; The names that the parameters of a `fn` bind. They are names between brackets, or a name, which
; takes all the arguments as a list.
(def parameter-list
  (fn [parameters] (if (symbol? parameters) (list parameters) (rest parameters))))

; What a function captures: the local variables of the environment around it that its body refers
; to, in the order of their first appearance. `found` collects them, the last one first.

(def free-in
  (fn [x bound environment found]
    (cond ((symbol? x)
           (if (and (lookup x environment) (not (member? x bound)) (not (member? x found)))
               (pair x found)
               found))
          ((not (pair? x)) found)
          ((identical? (first x) 'quote) found)
          ((identical? (first x) 'fn)
           (free-in-all (rest (rest x))
                        (append (parameter-list (second x)) bound)
                        environment
                        found))
          ((identical? (first x) 'let)
           (free-in-let (rest (second x)) (rest (rest x)) bound environment found))
          (t (free-in-all x bound environment found)))))
(def free-in-all
  (fn [list bound environment found]
    (if list
        (free-in-all (rest list) bound environment (free-in (first list) bound environment found))
        found)))
; Of the bindings that are left of a `let`, and then of its body.
(def free-in-let
  (fn [bindings body bound environment found]
    (if bindings
        (free-in-let (rest (rest bindings))
                     body
                     (pair (first bindings) bound)
                     environment
                     (free-in (second bindings) bound environment found))
        (free-in-all body bound environment found))))

; Expressions. `environment` is that of the locals, and `depth` the number of words that the body
; has pushed so far.

(def generate
  (fn [x environment depth tail]
    (cond ((symbol? x) (list (load-variable x environment) (finish tail)))
          ((pair? x) (generate-form x environment depth tail))
          (t (list (generate-constant x) (finish tail))))))

; `nil`, an integer or a string.
(def generate-constant
  (fn [x]
    (cond ((not x) (put-nil 0))
          ((integer? x) (constant 0 x))
          (t (static-string x)))))

(def generate-form
  (fn [form environment depth tail]
    (let [head (first form)]
      (cond ((identical? head 'quote) (list (generate-quote (second form)) (finish tail)))
            ((identical? head 'if) (generate-if (rest form) environment depth tail))
            ((identical? head 'fn) (list (generate-closure form environment) (finish tail)))
            ((identical? head 'def) (generate-definition (rest form) environment depth tail))
            ((identical? head 'let) (generate-let (rest form) environment depth tail))
            ((identical? head 'cond) (generate-cond (rest form) environment depth tail))
            ((identical? head 'and) (generate-and (rest form) environment depth tail))
            ((identical? head 'or) (generate-or (rest form) environment depth tail))
            (t (generate-call form environment depth tail))))))

; The expressions of a body, which are one or more: the value is that of the last.
(def generate-body
  (fn [expressions environment depth tail]
    (if (rest expressions)
        (list (generate (first expressions) environment depth nil)
              (generate-body (rest expressions) environment depth tail))
        (generate (first expressions) environment depth tail))))

; Evaluates each expression and pushes its value.
(def generate-pushed
  (fn [expressions environment depth]
    (if expressions
        (list (generate (first expressions) environment depth nil)
              (push 0)
              (generate-pushed (rest expressions) environment (+ depth 1))))))

; A quoted list or symbol is built the first time that it is evaluated, and kept in a slot of its
; own: each occurrence is one object. The slot holds 0, which no list or symbol is, until then.
(def generate-quote
  (fn [datum]
    (if (or (pair? datum) (symbol? datum))
        (let [slot (label)
              built (label)]
          (list (data-word slot 0)
                (load-slot 0 slot)
                (branch-if-not-zero 0 built)
                (build-datum datum)
                (store-slot 0 slot)
                built))
        (generate-constant datum))))

(def generate-if
  (fn [operands environment depth tail]
    (let [otherwise (label)
          end (label)
          branches (rest operands)]
      (list (generate (first operands) environment depth nil)
            (compare-immediate 0 2)
            (branch-if condition-equal otherwise)
            (generate (first branches) environment depth tail)
            (if (not tail) (branch end))
            otherwise
            (generate (second branches) environment depth tail)
            end))))

(def generate-clauses
  (fn [clauses environment depth tail end]
    (if clauses
        (let [next (label)]
          (list (generate (first (first clauses)) environment depth nil)
                (compare-immediate 0 2)
                (branch-if condition-equal next)
                (generate-body (rest (first clauses)) environment depth tail)
                (if (not tail) (branch end))
                next
                (generate-clauses (rest clauses) environment depth tail end)))
        (list (put-nil 0)
              (finish tail)))))

(def generate-cond
  (fn [clauses environment depth tail]
    (let [end (label)]
      (list (generate-clauses clauses environment depth tail end)
            end))))

; The operands of `and` or `or`: all but the last leave for `end` if the condition holds of the
; comparison of their value with `nil`.
(def generate-chain
  (fn [operands environment depth tail condition end]
    (if (rest operands)
        (list (generate (first operands) environment depth nil)
              (compare-immediate 0 2)
              (branch-if condition end)
              (generate-chain (rest operands) environment depth tail condition end))
        (generate (first operands) environment depth tail))))

(def generate-junction
  (fn [operands environment depth tail condition]
    (let [end (label)]
      (list (generate-chain operands environment depth tail condition end)
            end
            (finish tail)))))

(def generate-and
  (fn [operands environment depth tail]
    (if operands
        (generate-junction operands environment depth tail condition-equal)
        (generate 't environment depth tail))))
(def generate-or
  (fn [operands environment depth tail]
    (if operands
        (generate-junction operands environment depth tail condition-not-equal)
        (generate nil environment depth tail))))

; The bindings that are left of a `let`, and then its body. The value of a binding is evaluated with
; those before it, then pushed. `count` is the number of bindings so far, which the body leaves for
; the end.
(def generate-bindings
  (fn [bindings count body environment depth tail]
    (if bindings
        (list (generate (second bindings) environment depth nil)
              (push 0)
              (generate-bindings (rest (rest bindings))
                                 (+ count 1)
                                 body
                                 (pair (binding (first bindings) 'frame (- -1 depth)) environment)
                                 (+ depth 1)
                                 tail))
        (list (generate-body body environment depth tail)
              (if (not tail) (drop count))))))

(def generate-let
  (fn [operands environment depth tail]
    (generate-bindings (rest (first operands)) 0 (rest operands) environment depth tail)))

; The slot of a global is in the data at its definition.
(def generate-definition
  (fn [operands environment depth tail]
    (let [slot (global-slot (first operands))]
      (list (data-word slot 4)
            (generate (second operands) environment depth nil)
            (store-slot 0 slot)
            (put-nil 0)
            (finish tail)))))

; Functions.

(def load-captures
  (fn [names environment]
    (if names
        (list (load-variable (first names) environment)
              (push 0)
              (load-captures (rest names) environment)))))

; The captured values, the last one pushed last, into the function in x0.
(def store-captures
  (fn [index]
    (if (>= index 0)
        (list (pop 9)
              (store 9 0 (+ 16 (* 8 index)))
              (store-captures (- index 1))))))

; Makes the function in x0. Its code comes right after, and is branched over.
(def generate-closure
  (fn [form environment]
    (let [parameters (second form)
          body (rest (rest form))
          captured (reverse (free-in-all body (parameter-list parameters) environment nil))
          code (label)
          after (label)]
      (list (load-captures captured environment)
            (raw 0 (+ 16 (* 8 (length captured))))
            (allocate)
            (raw 9 (+ (shift-left (length captured) 8) 5))
            (store 9 0 0)
            (address 9 code)
            (store 9 0 8)
            (store-captures (- (length captured) 1))
            (add-immediate 0 0 3)
            (branch after)
            code
            (generate-function parameters body captured)
            after))))

(def parameter-environment
  (fn [parameters left environment]
    (if parameters
        (parameter-environment
          (rest parameters)
          (- left 1)
          (pair (binding (first parameters) 'frame (+ 2 left)) environment))
        environment)))

(def captured-environment
  (fn [names index environment]
    (if names
        (captured-environment (rest names)
                              (+ index 1)
                              (pair (binding (first names) 'captured index) environment))
        environment)))

; Replaces the arguments that were pushed, x1 of them, with the list of them, and puts the function
; back in x0. The pairs are allocated at once, so that x30 need be kept only over that call.
(def gather-arguments
  (fn []
    (let [again (label)
          done (label)]
      (list (shift-left-immediate 23 1 4)
            (move 0 23)
            (push 30)
            (allocate)
            (pop 30)
            (add 10 0 23)
            (put-nil 12)
            again
            (compare 0 10)
            (branch-if condition-equal done)
            (pop 11)
            (store 11 0 0)
            (store 12 0 8)
            (add-immediate 12 0 1)
            (add-immediate 0 0 16)
            (branch again)
            done
            (push 12)
            (load 0 28 8)))))

; A function whose parameters are a name takes any number of arguments, and gathers them into a list
; first: from then on, it is a function of one parameter.
(def generate-function
  (fn [parameters body captured]
    (let [names (parameter-list parameters)]
      (list (if (symbol? parameters)
                (gather-arguments)
                (list (compare-immediate 1 (length names))
                      (fail-unless condition-equal 32)))
            (push 30)
            (push 29)
            (push 25)
            (move 29 28)
            (move 25 0)
            (generate-body body
                           (parameter-environment
                             names
                             (length names)
                             (captured-environment captured 0 nil))
                           0
                           (length names))))))

; Calls.

(def pop-operands
  (fn [index]
    (if (>= index 0)
        (list (pop index)
              (pop-operands (- index 1))))))

; The entry of a primitive that a call of `head` is to be generated inline, or `nil`.
(def inline-entry
  (fn [head environment]
    (and (symbol? head)
         (not (lookup head environment))
         (or (entry-of head inline-primitives) (entry-of head compile-only-primitives)))))

(def generate-inline
  (fn [name operands environment depth tail]
    (list (generate-pushed operands environment depth)
          (pop-operands (- (length operands) 1))
          (emit-primitive name)
          (finish tail))))

(def generate-general-call
  (fn [form environment depth tail]
    (list (generate-pushed form environment depth)
          (if tail
              (tail-call (length (rest form)) tail)
              (call-function (length (rest form)))))))

; A primitive called with another number of operands than it takes is called like any function,
; which reports the error.
(def generate-call
  (fn [form environment depth tail]
    (let [entry (inline-entry (first form) environment)]
      (if (and entry (identical? (second entry) (length (rest form))))
          (generate-inline (first form) (rest form) environment depth tail)
          (generate-general-call form environment depth tail)))))

; Quoted data.

(def build-elements
  (fn [elements]
    (if elements
        (list (build-datum (first elements))
              (push 0)
              (build-elements (rest elements))))))

(def join-pairs
  (fn [count]
    (if (< 0 count)
        (list (move 22 0)
              (pop 21)
              (make-pair)
              (join-pairs (- count 1))))))

; The datum into x0.
(def build-datum
  (fn [datum]
    (cond ((symbol? datum)
           (list (load-global 'symbol)
                 (push 0)
                 (static-string (symbol-name datum))
                 (push 0)
                 (call-function 1)))
          ((pair? datum)
           (list (build-elements datum)
                 (put-nil 0)
                 (join-pairs (length datum))))
          (t (generate-constant datum)))))

(def generate-top-level (fn [form] (generate form nil 0 nil)))
