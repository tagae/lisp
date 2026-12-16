; What every executable has besides the code of its program: the start-up, which gets the memory and
; sets the registers up, the allocation routine, the exits of the errors and the handler of stack
; overflow. This is where the two systems differ.
;
; The stack of Lisp code is 8 MB of its own, with 1 MB below it that cannot be used: a push there
; faults, and the handler, which runs on the stack that the system gave the process, reports the
; overflow. The heap is 4 GB of addresses that cost nothing until they are used, made usable 16 MB
; at a time as allocation reaches them. Nothing is freed.

; Words of the data.
(def guard-slot "guard slot") ; The start of the memory below the stack.
(def heap-end-slot "heap end slot")
(def action-slot "action slot") ; What `sigaction` is given: four words.
(def fault-handler "fault handler")

; The kernel: a static object of type 6 and two words, the number of arguments that the system gave
; the process and the address of their vector. Only the code at the end of start-up has it, to give
; it to `main`.
(def kernel-object "kernel object")

(def stack-size 0x800000)
(def guard-size 0x100000)
(def heap-size 0x100000000)

; The system calls. Their numbers differ, and how the system is entered.

; Enters the system. The value is in x0: on an error, minus its number, as Linux gives it. macOS
; sets the carry flag instead, and gives the number as it is.
(def trap
  (fn []
    (per-system (list (supervisor-call 0x80)
                      (skip-if condition-unsigned-below) ; The carry flag is clear.
                      (subtract 0 31 0))
                (supervisor-call 0))))

(def system-call
  (fn [macos linux]
    (list (per-system (raw 16 macos) (raw 8 linux))
          (trap))))

(def write-call (fn [] (system-call 4 64)))
(def exit-call (fn [] (system-call 1 94)))

; The constants that the runtime is written with, each with its value on macOS and on Linux.
(def system-constants
  '((runtime-read-call 3 63)
    (runtime-write-call 4 64)
    (runtime-close-call 6 57)
    (runtime-exit-call 1 94)
    (runtime-open-call 463 56) ; `openat`: arm64 Linux has no `open`.
    (runtime-working-directory -2 -100) ; What `openat` takes for it.
    (runtime-write-flags 0x601 0x241))) ; To write, creating the file or emptying it.

; Reserves `size` bytes of addresses that cannot be used yet, and leaves their start in x0.
(def reserve
  (fn [size]
    (list (raw 0 0)
          (raw 1 size)
          (raw 2 0) ; No access.
          (per-system (raw 3 0x1002) (raw 3 0x22)) ; Private and anonymous.
          (raw 9 1)
          (subtract 4 31 9) ; No file.
          (raw 5 0)
          (system-call 197 222) ; mmap
          (compare-immediate 0 0)
          (fail-unless condition-at-least 38))))

; Makes memory readable and writable: x0 is its start and x1 its length.
(def protect
  (fn []
    (list (raw 2 3)
          (system-call 74 226) ; mprotect
          (compare-immediate 0 0)
          (fail-unless condition-equal 38))))

(def set-up-stack
  (fn []
    (list (reserve (+ guard-size stack-size))
          (store-slot 0 guard-slot)
          (move 19 0)
          (raw 9 guard-size)
          (add 0 19 9)
          (raw 1 stack-size)
          (protect)
          (raw 9 (+ guard-size stack-size))
          (add 28 19 9))))

(def set-up-heap
  (fn []
    (list (reserve heap-size)
          (move 26 0)
          (move 27 0)
          (raw 9 heap-size)
          (add 10 0 9)
          (store-slot 10 heap-end-slot))))

; The action is the handler, then on macOS the code that the system enters, which is the handler
; too, an empty mask and the flags; on Linux the flags, no restorer and an empty mask. The handler
; never returns. The flags ask for the details of the fault.
(def set-up-action
  (fn []
    (list (address 10 action-slot)
          (address 9 fault-handler)
          (store 9 10 0)
          (per-system (list (store 9 10 8)
                            (raw 9 0x4000000000) ; SA_SIGINFO, above an empty mask.
                            (store 9 10 16))
                      (list (raw 9 4) ; SA_SIGINFO
                            (store 9 10 8))))))

(def handle-signal
  (fn [signal]
    (list (raw 0 signal)
          (address 1 action-slot)
          (raw 2 0)
          (raw 3 8) ; The size of a mask, for Linux.
          (system-call 46 134) ; sigaction
          (compare-immediate 0 0)
          (fail-unless condition-equal 38))))

; The symbol `t`, which exists before anything runs: predicates give it.
(def make-truth
  (fn []
    (list (static-string "t")
          (emit-make-symbol)
          (store-slot 0 truth-slot))))

; The entry point. macOS calls it with the number of arguments and their vector, and Linux leaves
; them on the stack.
(def emit-start-up
  (fn []
    (list (per-system nil
                      (list (load 0 31 0)
                            (add-immediate 1 31 8)))
          (address 9 kernel-object)
          (store 0 9 8)
          (store 1 9 16)
          (set-up-stack)
          (set-up-heap)
          (set-up-action)
          (handle-signal 11) ; SIGSEGV
          (per-system (handle-signal 10) (handle-signal 7)) ; SIGBUS
          (make-truth)
          (move 29 28)
          (put-nil 25))))

; What comes after the top-level forms: the runtime's `runtime-start`, which calls `main`, gets the
; kernel, and then the program is over.
(def emit-main
  (fn []
    (list (load-global 'runtime-start)
          (push 0)
          (static kernel-object)
          (push 0)
          (call-function 1)
          (raw 0 0)
          (exit-call))))

(def emit-allocate
  (fn []
    (let [fits (label)]
      (list allocate-routine
            (add 9 27 0)
            (compare 9 26)
            (branch-if condition-unsigned-at-most fits)
            (load-slot 10 heap-end-slot)
            (compare 9 10)
            (fail-unless condition-unsigned-at-most 38)
            ; What is missing, rounded up to 16 MB.
            (subtract 19 9 26)
            (raw 10 0xFFFFFF)
            (add 19 19 10)
            (shift-right-immediate 19 19 24)
            (shift-left-immediate 19 19 24)
            (move 20 9)
            (move 0 26)
            (move 1 19)
            (protect)
            (add 26 26 19)
            (move 9 20)
            fits
            (move 0 27)
            (move 27 9)
            (return)))))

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
    (37 "error: stack overflow\n")
    (38 "error: out of memory\n")
    (70 "internal error: memory fault\n")))

; The code that reports an error has the message as its name.
(def error-label (fn [status] (second (entry-of status error-messages))))

; Each error loads its message, its length and its status, and goes to the code that writes the one
; and exits with the other.
(def emit-errors
  (fn [messages die]
    (if messages
        (let [status (first (first messages))
              message (second (first messages))
              text (label)]
          (list (data text 1 (string->bytes message))
                (error-label status)
                (address 1 text)
                (raw 2 (string-length message))
                (raw 3 status)
                (branch die)
                (emit-errors (rest messages) die))))))

(def emit-die
  (fn [die]
    (list die
          (move 19 3)
          (raw 0 2)
          (write-call)
          (move 0 19)
          (exit-call))))

; The system enters it with the details of the fault in x3 on macOS and in x1 on Linux, and the
; address that faulted is in them. A fault below the stack is an overflow.
(def emit-fault-handler
  (fn []
    (list fault-handler
          (per-system (load 9 3 24) (load 9 1 16))
          (load-slot 10 guard-slot)
          (subtract 9 9 10)
          (raw 10 guard-size)
          (compare 9 10)
          (skip-if condition-unsigned-at-least)
          (branch (error-label 37))
          (branch (error-label 70)))))

; The words of the data that are not the program's globals.
(def emit-slots
  (fn []
    (list (data-word truth-slot 0)
          (data-word symbols-slot 2)
          (data-word unbound-slot 4)
          (data-word guard-slot 0)
          (data-word heap-end-slot 0)
          (data action-slot 8 (zeros 32))
          (data kernel-object
                8
                (binary->bytes (list (little-64 (+ (shift-left 2 8) 6))
                                     (zeros 16)))))))

(def emit-routines
  (fn []
    (let [die (label)]
      (list (emit-slots)
            (emit-allocate)
            (emit-errors error-messages die)
            (emit-die die)
            (emit-fault-handler)))))
