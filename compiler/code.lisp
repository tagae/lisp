; The code generator: a straight walk of checked forms that emits ARM64 code as it goes. No
; intermediate representation, and nothing is optimized.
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

; A compiler run compiles one program. What the code generator keeps is made as it is loaded, and
; what changes as it goes is held in cells: vectors of one element.

(def asm (assembly))           ; The assembly being filled.
(def global-slots (table))     ; A table from names to the labels of the globals in the data.
(def pending (vector 1))       ; The functions whose code is still to be generated.
(def literals (vector 1))      ; The quoted literals of the program, each with its slot.
(def error-labels (vector 71)) ; A vector from exit statuses to the code that reports the error.
(def allocate-routine (label))

; Data. What is in the data holds no address: the executable can be loaded anywhere.

; A word of data, aligned.
(def data-slot!
  (fn (initial)
    (let ((slot (label)))
      (do (align! (assembly-data asm) 8)
          (place-data! asm slot)
          (emit-64! (assembly-data asm) initial)
          slot))))

; A string object, built here once and for all.
(def static-string!
  (fn (string)
    (let ((place (label)))
      (do (align! (assembly-data asm) 8)
          (place-data! asm place)
          (emit-64! (assembly-data asm) (+ (shift-left (string-length string) 8) 2))
          (buffer-add-string! (assembly-data asm) string)
          (align! (assembly-data asm) 8)
          place))))

(def truth-slot (data-slot! 0)) ; Holds the symbol `t`.

; A global without a definition holds the word 4, which is no value.
(def global-slot
  (fn (name)
    (or (table-get global-slots (symbol-name name))
        (let ((slot (data-slot! 4)))
          (do (table-set! global-slots (symbol-name name) slot)
              slot)))))

; Common sequences.

(def push! (fn (register) (store-moving-first! asm register 28 -8)))
(def pop! (fn (register) (load-moving-after! asm register 28 8)))
(def drop!
  (fn (count) (if (< 0 count) (add-immediate! asm 28 28 (* 8 count)))))

(def error-label (fn (status) (vector-get error-labels status)))
; The error is far away, so a branch to it goes over an unconditional one.
(def fail-unless!
  (fn (condition status)
    (do (skip-if! asm condition)
        (branch! asm (error-label status)))))
(def fail-unless-zero!
  (fn (register status)
    (do (skip-if-zero! asm register)
        (branch! asm (error-label status)))))
(def fail-if-zero!
  (fn (register status)
    (do (skip-if-not-zero! asm register)
        (branch! asm (error-label status)))))

; Compares the tag of a register with `tag`. Uses x9.
(def compare-tag!
  (fn (register tag)
    (do (low-bits! asm 9 register 3)
        (compare-immediate! asm 9 tag))))

; Fails with `status` unless the register holds an object of this type. Uses x9.
(def check-object!
  (fn (register type status)
    (do (compare-tag! register 3)
        (fail-unless! condition-equal status)
        (load-byte! asm 9 register -3)
        (compare-immediate! asm 9 type)
        (fail-unless! condition-equal status))))

(def halfword (fn (n i) (bit-and (shift-right n (* 16 i)) 0xFFFF)))
(def raw-halfword!
  (fn (register n i)
    (if (< 0 (halfword n i)) (movk! asm register (halfword n i) i))))
; Puts a number from 0 to 2^48 - 1 in the register, as it is, with no tag.
(def raw!
  (fn (register n)
    (do (movz! asm register (halfword n 0) 0)
        (raw-halfword! register n 1)
        (raw-halfword! register n 2))))

(def tagged-halfword!
  (fn (register bits i)
    (if (< 0 bits) (movk! asm register bits i))))
; Puts the fixnum n in the register: the word is 8n, which is built 16 bits at a time, since it need
; not fit a fixnum itself.
(def constant!
  (fn (register n)
    (do (movz! asm register (shift-left (bit-and n 0x1FFF) 3) 0)
        (tagged-halfword! register (bit-and (shift-right n 13) 0xFFFF) 1)
        (tagged-halfword! register (bit-and (shift-right n 29) 0xFFFF) 2)
        (tagged-halfword! register (bit-and (shift-right n 45) 0xFFFF) 3))))

(def nil! (fn (register) (movz! asm register 2 0)))

; The word of the data that the label names.
(def load-slot!
  (fn (register slot)
    (do (address! asm register slot)
        (load! asm register register 0))))

; Puts a static object in x0, tagged.
(def static!
  (fn (place)
    (do (address! asm 0 place)
        (add-immediate! asm 0 0 3))))

; x0 bytes of heap, a multiple of 8, which the routine returns the address of in x0. It uses x0, x1,
; x2, x9, x10, x16, x17, x19, x20 and x30, but not x21 to x24.
(def allocate! (fn () (call! asm allocate-routine)))

; Makes the pair of x21 and x22 in x0.
(def make-pair!
  (fn ()
    (do (raw! 0 16)
        (allocate!)
        (store! asm 21 0 0)
        (store! asm 22 0 8)
        (add-immediate! asm 0 0 1))))

; Return and calls.

; Leaves the function, which has `parameters` parameters, with the value in x0.
(def return-from!
  (fn (parameters)
    (do (move! asm 28 29)
        (pop! 25)
        (pop! 29)
        (pop! 30)
        (drop! (+ parameters 1))
        (return! asm))))

; `tail` is `nil`, or, for an expression in tail position, the number of parameters of the function
; that it is the end of.
(def done! (fn (tail) (if tail (return-from! tail))))

; With the function and `count` arguments pushed: the function into x0, which must be one.
(def load-function!
  (fn (count)
    (do (load! asm 0 28 (* 8 count))
        (check-object! 0 5 31))))

(def call-function!
  (fn (count)
    (do (load-function! count)
        (raw! 1 count)
        (load! asm 9 0 5)
        (call-register! asm 9))))

; Copies the words that were pushed last, highest first, to where x10 points downward.
(def slide!
  (fn (left)
    (if (>= left 0)
        (do (load! asm 11 28 (* 8 left))
            (store-moving-after! asm 11 10 -8)
            (slide! (- left 1))))))

; A call that takes the place of the frame of the function, which has `parameters` parameters: the
; new function and arguments move up over the old ones, and the callee returns to our caller.
(def tail-call!
  (fn (count parameters)
    (do (load-function! count)
        (load! asm 30 29 16)
        (load! asm 9 29 8)
        (load! asm 25 29 0)
        (add-immediate! asm 10 29 (+ 24 (* 8 parameters)))
        (slide! count)
        (add-immediate! asm 28 10 8)
        (move! asm 29 9)
        (raw! 1 count)
        (load! asm 9 0 5)
        (jump-register! asm 9))))

; Variables.

; An environment is a list of (name kind . n): a local is `frame`, n words from x29, or `captured`,
; the n-th captured value.
(def binding
  (fn (name kind n) (pair name (pair kind n))))
(def lookup
  (fn (name environment)
    (cond ((not environment) nil)
          ((identical? (first (first environment)) name) (first environment))
          (t (lookup name (rest environment))))))

(def load-frame!
  (fn (words)
    (if (>= words -32)
        (load! asm 0 29 (* 8 words))
        (do (subtract-immediate! asm 9 29 (* -8 words))
            (load! asm 0 9 0)))))

(def load-captured!
  (fn (index)
    (let ((offset (+ 13 (* 8 index))))
      (if (< offset 256)
          (load! asm 0 25 offset)
          (do (add-immediate! asm 9 25 offset)
              (load! asm 0 9 0))))))

(def load-global!
  (fn (name)
    (do (load-slot! 0 (global-slot name))
        (compare-immediate! asm 0 4)
        (fail-unless! condition-not-equal 30))))

(def load-variable!
  (fn (name environment)
    (if (identical? name 't)
        (load-slot! 0 truth-slot)
        (let ((found (lookup name environment)))
          (cond ((not found) (load-global! name))
                ((identical? (first (rest found)) 'frame) (load-frame! (rest (rest found))))
                (t (load-captured! (rest (rest found)))))))))

; What a function captures: the local variables of the environment around it that its body refers
; to, in the order of their first appearance. `found` collects them, the last one first.

(def free-in
  (fn (x bound environment found)
    (cond ((symbol? x)
           (if (and (lookup x environment) (not (member? x bound)) (not (member? x found)))
               (pair x found)
               found))
          ((not (pair? x)) found)
          ((identical? (first x) 'quote) found)
          ((identical? (first x) 'fn)
           (free-in (third x) (append (parameter-list (second x)) bound) environment found))
          ((identical? (first x) 'let)
           (free-in (third x)
                    (append (map first (second x)) bound)
                    environment
                    (free-in-values (second x) bound environment found)))
          (t (free-in-all x bound environment found)))))
(def free-in-all
  (fn (list bound environment found)
    (if list
        (free-in-all (rest list) bound environment (free-in (first list) bound environment found))
        found)))
(def free-in-values
  (fn (bindings bound environment found)
    (if bindings
        (free-in-values (rest bindings)
                        bound
                        environment
                        (free-in (second (first bindings)) bound environment found))
        found)))

; Expressions. `environment` is that of the locals, and `depth` the number of words that the body
; has pushed so far.

(def generate
  (fn (x environment depth tail)
    (cond ((symbol? x) (do (load-variable! x environment) (done! tail)))
          ((pair? x) (generate-form x environment depth tail))
          (t (do (generate-constant! x) (done! tail))))))

; `nil`, an integer or a string.
(def generate-constant!
  (fn (x)
    (cond ((not x) (nil! 0))
          ((integer? x) (constant! 0 x))
          (t (static! (static-string! x))))))

(def generate-form
  (fn (form environment depth tail)
    (let ((head (first form)))
      (cond ((identical? head 'quote) (do (generate-quote form) (done! tail)))
            ((identical? head 'if) (generate-if (rest form) environment depth tail))
            ((identical? head 'fn) (do (generate-closure form environment depth) (done! tail)))
            ((identical? head 'def) (generate-definition (rest form) environment depth tail))
            ((identical? head 'do) (generate-do (rest form) environment depth tail))
            ((identical? head 'let) (generate-let (rest form) environment depth tail))
            ((identical? head 'cond) (generate-cond (rest form) environment depth tail))
            ((identical? head 'and) (generate-and (rest form) environment depth tail))
            ((identical? head 'or) (generate-or (rest form) environment depth tail))
            (t (generate-call form environment depth tail))))))

; The expressions of a `do`.
(def generate-do
  (fn (expressions environment depth tail)
    (cond ((not expressions) (do (nil! 0) (done! tail)))
          ((not (rest expressions)) (generate (first expressions) environment depth tail))
          (t (do (generate (first expressions) environment depth nil)
                 (generate-do (rest expressions) environment depth tail))))))

; Evaluates each expression and pushes its value.
(def generate-pushed
  (fn (expressions environment depth)
    (if expressions
        (do (generate (first expressions) environment depth nil)
            (push! 0)
            (generate-pushed (rest expressions) environment (+ depth 1))))))

(def slot-of-literal
  (fn (form entries)
    (cond ((not entries) (panic "a literal without a slot"))
          ((identical? form (first (first entries))) (rest (first entries)))
          (t (slot-of-literal form (rest entries))))))

(def generate-quote
  (fn (form)
    (let ((datum (second form)))
      (if (or (pair? datum) (symbol? datum))
          (load-slot! 0 (slot-of-literal form (vector-get literals 0)))
          (generate-constant! datum)))))

(def generate-if
  (fn (operands environment depth tail)
    (let ((otherwise (label))
          (end (label))
          (branches (rest operands)))
      (do (generate (first operands) environment depth nil)
          (compare-immediate! asm 0 2)
          (branch-if! asm condition-equal otherwise)
          (generate (first branches) environment depth tail)
          (if (not tail) (branch! asm end))
          (place! asm otherwise)
          (generate (if (rest branches) (second branches)) environment depth tail)
          (place! asm end)))))

(def generate-clauses
  (fn (clauses environment depth tail end)
    (if clauses
        (let ((next (label)))
          (do (generate (first (first clauses)) environment depth nil)
              (compare-immediate! asm 0 2)
              (branch-if! asm condition-equal next)
              (generate (second (first clauses)) environment depth tail)
              (if (not tail) (branch! asm end))
              (place! asm next)
              (generate-clauses (rest clauses) environment depth tail end)))
        (do (nil! 0)
            (done! tail)))))

(def generate-cond
  (fn (clauses environment depth tail)
    (let ((end (label)))
      (do (generate-clauses clauses environment depth tail end)
          (place! asm end)))))

; The operands of `and` or `or`: all but the last leave for `end` if the condition holds of the
; comparison of their value with `nil`.
(def generate-chain
  (fn (operands environment depth tail condition end)
    (if (rest operands)
        (do (generate (first operands) environment depth nil)
            (compare-immediate! asm 0 2)
            (branch-if! asm condition end)
            (generate-chain (rest operands) environment depth tail condition end))
        (generate (first operands) environment depth tail))))

(def generate-junction
  (fn (operands environment depth tail condition)
    (let ((end (label)))
      (do (generate-chain operands environment depth tail condition end)
          (place! asm end)
          (done! tail)))))

(def generate-and
  (fn (operands environment depth tail)
    (if operands
        (generate-junction operands environment depth tail condition-equal)
        (generate 't environment depth tail))))
(def generate-or
  (fn (operands environment depth tail)
    (if operands
        (generate-junction operands environment depth tail condition-not-equal)
        (generate nil environment depth tail))))

; Pushes the values of the bindings, each evaluated outside of them, and gives the environment with
; them.
(def generate-bindings
  (fn (bindings environment depth extended)
    (if bindings
        (do (generate (second (first bindings)) environment depth nil)
            (push! 0)
            (generate-bindings
              (rest bindings)
              environment
              (+ depth 1)
              (pair (binding (first (first bindings)) 'frame (- -1 depth)) extended)))
        extended)))

; The environment of the body of a `let`: the bindings, then what was around it.
(def let-environment
  (fn (bindings environment depth)
    (append (generate-bindings bindings environment depth nil) environment)))

(def generate-let
  (fn (operands environment depth tail)
    (let ((bindings (first operands)))
      (let ((count (length bindings))
            (extended (let-environment bindings environment depth)))
        (do (generate (second operands) extended (+ depth count) tail)
            (if (not tail) (drop! count)))))))

(def generate-definition
  (fn (operands environment depth tail)
    (do (generate (second operands) environment depth nil)
        (address! asm 9 (global-slot (first operands)))
        (store! asm 0 9 0)
        (nil! 0)
        (done! tail))))

; Functions.

(def load-captures!
  (fn (names environment)
    (if names
        (do (load-variable! (first names) environment)
            (push! 0)
            (load-captures! (rest names) environment)))))

; The captured values, the last one pushed last, into the function in x0.
(def store-captures!
  (fn (index)
    (if (>= index 0)
        (do (pop! 9)
            (store! asm 9 0 (+ 16 (* 8 index)))
            (store-captures! (- index 1))))))

; Makes the function in x0 and leaves its code for later.
(def generate-closure
  (fn (form environment depth)
    (let ((parameters (second form))
          (body (third form)))
      (let ((captured (reverse (free-in body (parameter-list parameters) environment nil)))
            (code (label))
            (function (vector 4)))
        (do (vector-set! function 0 code)
            (vector-set! function 1 parameters)
            (vector-set! function 2 body)
            (vector-set! function 3 captured)
            (vector-set! pending 0 (pair function (vector-get pending 0)))
            (load-captures! captured environment)
            (raw! 0 (+ 16 (* 8 (length captured))))
            (allocate!)
            (raw! 9 (+ (shift-left (length captured) 8) 5))
            (store! asm 9 0 0)
            (address! asm 9 code)
            (store! asm 9 0 8)
            (store-captures! (- (length captured) 1))
            (add-immediate! asm 0 0 3))))))

(def parameter-environment
  (fn (parameters left environment)
    (if parameters
        (parameter-environment
          (rest parameters)
          (- left 1)
          (pair (binding (first parameters) 'frame (+ 2 left)) environment))
        environment)))

(def captured-environment
  (fn (names index environment)
    (if names
        (captured-environment (rest names)
                              (+ index 1)
                              (pair (binding (first names) 'captured index) environment))
        environment)))

; Replaces the arguments that were pushed, x1 of them, with the list of them, and puts the function
; back in x0. The pairs are allocated at once, so that x30 need be kept only over that call.
(def gather-arguments!
  (fn ()
    (let ((again (label))
          (done (label)))
      (do (shift-left! asm 23 1 4)
          (move! asm 0 23)
          (push! 30)
          (allocate!)
          (pop! 30)
          (add! asm 10 0 23)
          (nil! 12)
          (place! asm again)
          (compare! asm 0 10)
          (branch-if! asm condition-equal done)
          (pop! 11)
          (store! asm 11 0 0)
          (store! asm 12 0 8)
          (add-immediate! asm 12 0 1)
          (add-immediate! asm 0 0 16)
          (branch! asm again)
          (place! asm done)
          (push! 12)
          (load! asm 0 28 8)))))

; A function whose parameters are a name takes any number of arguments, and gathers them into a list
; first: from then on, it is a function of one parameter.
(def generate-function
  (fn (function)
    (let ((parameters (vector-get function 1)))
      (let ((count (length (parameter-list parameters))))
        (do (place! asm (vector-get function 0))
            (if (symbol? parameters)
                (gather-arguments!)
                (do (compare-immediate! asm 1 count)
                    (fail-unless! condition-equal 32)))
            (push! 30)
            (push! 29)
            (push! 25)
            (move! asm 29 28)
            (move! asm 25 0)
            (generate (vector-get function 2)
                           (parameter-environment
                             (parameter-list parameters)
                             count
                             (captured-environment (vector-get function 3) 0 nil))
                           0
                           count))))))

; Generates the functions that are waiting, and those that they make wait.
(def generate-pending
  (fn ()
    (if (vector-get pending 0)
        (let ((function (first (vector-get pending 0))))
          (do (vector-set! pending 0 (rest (vector-get pending 0)))
              (generate-function function)
              (generate-pending))))))

; Calls.

(def pop-operands!
  (fn (index)
    (if (>= index 0)
        (do (pop! index)
            (pop-operands! (- index 1))))))

; The entry of a primitive that a call of `head` is to be generated inline, or `nil`.
(def inline-entry
  (fn (head environment)
    (and (symbol? head)
         (not (lookup head environment))
         (or (entry-of head inline-primitives) (entry-of head compile-only-primitives)))))

(def generate-inline
  (fn (name operands environment depth tail)
    (do (generate-pushed operands environment depth)
        (pop-operands! (- (length operands) 1))
        (emit-primitive! name)
        (done! tail))))

(def generate-general-call
  (fn (form environment depth tail)
    (do (generate-pushed form environment depth)
        (if tail
            (tail-call! (length (rest form)) tail)
            (call-function! (length (rest form)))))))

; A primitive called with another number of operands than it takes is called like any function,
; which reports the error.
(def generate-call
  (fn (form environment depth tail)
    (let ((entry (inline-entry (first form) environment)))
      (if (and entry (identical? (second entry) (length (rest form))))
          (generate-inline (first form) (rest form) environment depth tail)
          (generate-general-call form environment depth tail)))))

; Literals. A quoted list or symbol is built before the top-level form that holds it runs, and kept
; in a slot of its own: each occurrence is one object.

(def build-data
  (fn (elements count)
    (if elements
        (do (build-datum (first elements))
            (push! 0)
            (build-data (rest elements) (+ count 1)))
        count)))

(def join-pairs!
  (fn (count)
    (if (< 0 count)
        (do (move! asm 22 0)
            (pop! 21)
            (make-pair!)
            (join-pairs! (- count 1))))))

; The datum into x0.
(def build-datum
  (fn (datum)
    (cond ((symbol? datum)
           (do (load-global! 'symbol)
               (push! 0)
               (static! (static-string! (symbol-name datum)))
               (push! 0)
               (call-function! 1)))
          ((pair? datum)
           (let ((count (build-data datum 0)))
             (do (nil! 0)
                 (join-pairs! count))))
          (t (generate-constant! datum)))))

(def build-literal
  (fn (form)
    (let ((datum (second form)))
      (if (or (pair? datum) (symbol? datum))
          (let ((slot (data-slot! 0)))
            (do (build-datum datum)
                (address! asm 9 slot)
                (store! asm 0 9 0)
                (vector-set! literals 0 (pair (pair form slot) (vector-get literals 0)))))))))

(def build-literals
  (fn (x)
    (if (pair? x)
        (if (identical? (first x) 'quote)
            (build-literal x)
            (build-literals-in x)))))
(def build-literals-in
  (fn (list)
    (if list
        (do (build-literals (first list))
            (build-literals-in (rest list))))))

(def generate-top-level
  (fn (forms)
    (if forms
        (do (build-literals (first forms))
            (generate (first forms) nil 0 nil)
            (generate-top-level (rest forms))))))
