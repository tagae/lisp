; What every executable has besides the code of its program: the start-up, which gets the memory and
; sets the registers up, the allocation routine, the exits of the errors and the handler of stack
; overflow. This is where the two systems differ.
;
; The stack of Lisp code is 8 MB of its own, with 1 MB below it that cannot be used: a push there
; faults, and the handler, which runs on the stack that the system gave the process, reports the
; overflow. The heap is 4 GB of addresses that cost nothing until they are used, made usable 16 MB
; at a time as allocation reaches them. Nothing is freed.

(def target-system nil) ; `macos` or `linux`.

(def argument-count-slot nil)
(def argument-vector-slot nil)
(def guard-slot nil)    ; The start of the memory below the stack.
(def heap-end-slot nil)
(def action-slot nil)   ; What `sigaction` is given.
(def fault-handler nil)

(def stack-size 0x800000)
(def guard-size 0x100000)
(def heap-size 0x100000000)

(def macos? (fn () (identical? target-system 'macos)))
(def per-system (fn (macos linux) (if (macos?) macos linux)))

; The system calls. Their numbers differ, and how the system is entered.

(def system-call-register (fn () (per-system 16 8)))

; Enters the system. The value is in x0: on an error, minus its number, as Linux gives it. macOS
; sets the carry flag instead, and gives the number as it is.
(def trap!
  (fn ()
    (if (macos?)
        (do (supervisor-call! asm 0x80)
            (skip-if! asm condition-unsigned-below) ; The carry flag is clear.
            (subtract! asm 0 31 0))
        (supervisor-call! asm 0))))

(def system-call!
  (fn (macos linux)
    (do (raw! (system-call-register) (per-system macos linux))
        (trap!))))

(def write-call! (fn () (system-call! 4 64)))
(def exit-call! (fn () (system-call! 1 94)))

; Reserves `size` bytes of addresses that cannot be used yet, and leaves their start in x0.
(def reserve!
  (fn (size)
    (do (raw! 0 0)
        (raw! 1 size)
        (raw! 2 0) ; No access.
        (raw! 3 (per-system 0x1002 0x22)) ; Private and anonymous.
        (raw! 9 1)
        (subtract! asm 4 31 9) ; No file.
        (raw! 5 0)
        (system-call! 197 222) ; mmap
        (compare-immediate! asm 0 0)
        (fail-unless! condition-at-least 39))))

; Makes memory readable and writable: x0 is its start and x1 its length.
(def protect!
  (fn ()
    (do (raw! 2 3)
        (system-call! 74 226) ; mprotect
        (compare-immediate! asm 0 0)
        (fail-unless! condition-equal 39))))

(def store-slot!
  (fn (register slot)
    (do (address! asm 9 slot)
        (store! asm register 9 0))))

(def set-up-stack!
  (fn ()
    (do (reserve! (+ guard-size stack-size))
        (store-slot! 0 guard-slot)
        (move! asm 19 0)
        (raw! 9 guard-size)
        (add! asm 0 19 9)
        (raw! 1 stack-size)
        (protect!)
        (raw! 9 (+ guard-size stack-size))
        (add! asm 28 19 9))))

(def set-up-heap!
  (fn ()
    (do (reserve! heap-size)
        (move! asm 26 0)
        (move! asm 27 0)
        (raw! 9 heap-size)
        (add! asm 10 0 9)
        (store-slot! 10 heap-end-slot))))

; The action is the handler, then on macOS the code that the system enters, which is the handler
; too, an empty mask and the flags; on Linux the flags, no restorer and an empty mask. The handler
; never returns. The flags ask for the details of the fault.
(def set-up-action!
  (fn ()
    (do (address! asm 10 action-slot)
        (address! asm 9 fault-handler)
        (store! asm 9 10 0)
        (if (macos?)
            (do (store! asm 9 10 8)
                (raw! 9 0x4000000000) ; SA_SIGINFO, above an empty mask.
                (store! asm 9 10 16))
            (do (raw! 9 4) ; SA_SIGINFO
                (store! asm 9 10 8))))))

(def handle-signal!
  (fn (signal)
    (do (raw! 0 signal)
        (address! asm 1 action-slot)
        (raw! 2 0)
        (raw! 3 8) ; The size of a mask, for Linux.
        (system-call! 46 134) ; sigaction
        (compare-immediate! asm 0 0)
        (fail-unless! condition-equal 39))))

; The symbol `t`, which exists before anything runs: predicates give it.
(def make-truth!
  (fn ()
    (do (static! (static-string! "t"))
        (emit-make-symbol!)
        (store-slot! 0 truth-slot))))

; The entry point. macOS calls it with the number of arguments and their vector, and Linux leaves
; them on the stack.
(def emit-start-up!
  (fn ()
    (do (if (not (macos?))
            (do (load! asm 0 31 0)
                (add-immediate! asm 1 31 8)))
        (store-slot! 0 argument-count-slot)
        (store-slot! 1 argument-vector-slot)
        (set-up-stack!)
        (set-up-heap!)
        (set-up-action!)
        (handle-signal! 11) ; SIGSEGV
        (handle-signal! (per-system 10 7)) ; SIGBUS
        (make-truth!)
        (move! asm 29 28)
        (nil! 25))))

(def emit-exit!
  (fn ()
    (do (raw! 0 0)
        (exit-call!))))

(def emit-allocate!
  (fn ()
    (let ((fits (label)))
      (do (place! asm allocate-routine)
          (add! asm 9 27 0)
          (compare! asm 9 26)
          (branch-if! asm condition-unsigned-at-most fits)
          (load-slot! 10 heap-end-slot)
          (compare! asm 9 10)
          (fail-unless! condition-unsigned-at-most 39)
          ; What is missing, rounded up to 16 MB.
          (subtract! asm 19 9 26)
          (raw! 10 0xFFFFFF)
          (add! asm 19 19 10)
          (shift-right! asm 19 19 24)
          (shift-left! asm 19 19 24)
          (move! asm 20 9)
          (move! asm 0 26)
          (move! asm 1 19)
          (protect!)
          (add! asm 26 26 19)
          (move! asm 9 20)
          (place! asm fits)
          (move! asm 0 27)
          (move! asm 27 9)
          (return! asm)))))

; The errors that compiled code finds, and 70 for a fault that is none of them. The runtime reports
; the others itself.
(def error-messages
  '((30 "error: unbound variable\n")
    (31 "error: not a function\n")
    (32 "error: wrong number of arguments\n")
    (33 "error: wrong type\n")
    (34 "error: index out of range\n")
    (35 "error: value out of range\n")
    (36 "error: division by zero\n")
    (37 "error: shift count out of range\n")
    (38 "error: stack overflow\n")
    (39 "error: out of memory\n")
    (70 "internal error: memory fault\n")))

(def make-error-labels!
  (fn (messages)
    (if messages
        (do (vector-set! error-labels (first (first messages)) (label))
            (make-error-labels! (rest messages))))))

; Each error loads its message, its length and its status, and goes to the code that writes the one
; and exits with the other.
(def emit-errors!
  (fn (messages die)
    (if messages
        (let ((status (first (first messages)))
              (message (second (first messages)))
              (text (label)))
          (do (place-data! asm text)
              (buffer-add-string! (assembly-data asm) message)
              (place! asm (error-label status))
              (address! asm 1 text)
              (raw! 2 (string-length message))
              (raw! 3 status)
              (branch! asm die)
              (emit-errors! (rest messages) die))))))

(def emit-die!
  (fn (die)
    (do (place! asm die)
        (move! asm 19 3)
        (raw! 0 2)
        (write-call!)
        (move! asm 0 19)
        (exit-call!))))

; The system enters it with the details of the fault in x3 on macOS and in x1 on Linux, and the
; address that faulted is in them. A fault below the stack is an overflow.
(def emit-fault-handler!
  (fn ()
    (do (place! asm fault-handler)
        (if (macos?)
            (load! asm 9 3 24)
            (load! asm 9 1 16))
        (load-slot! 10 guard-slot)
        (subtract! asm 9 9 10)
        (raw! 10 guard-size)
        (compare! asm 9 10)
        (skip-if! asm condition-unsigned-at-least)
        (branch! asm (error-label 38))
        (branch! asm (error-label 70)))))

(def emit-routines!
  (fn ()
    (let ((die (label)))
      (do (emit-allocate!)
          (emit-errors! error-messages die)
          (emit-die! die)
          (emit-fault-handler!)))))

; A new assembly, with what the generator and the routines share.
(def begin-program!
  (fn (target)
    (do (set! target-system target)
        (set! asm (assembly))
        (set! global-slots (table))
        (set! pending nil)
        (set! literals nil)
        (set! error-labels (vector 71))
        (make-error-labels! error-messages)
        (set! allocate-routine (label))
        (set! fault-handler (label))
        (set! truth-slot (data-slot! 0))
        (set! argument-count-slot (data-slot! 0))
        (set! argument-vector-slot (data-slot! 0))
        (set! guard-slot (data-slot! 0))
        (set! heap-end-slot (data-slot! 0))
        (set! action-slot (data-slot! 0))
        (data-slot! 0)
        (data-slot! 0)
        (data-slot! 0))))
