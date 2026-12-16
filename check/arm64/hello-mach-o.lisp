; Writes an arm64 macOS executable to the path that is the first argument, by hand: it writes
; `Hello` three times and exits with status 7. Loaded after the prelude, the assembler, the
; instructions of ARM64 and the Mach-O writer.
;
; It is small, but needs what any program does: code that reads and writes its data, a loop, a
; forward branch, and system calls, whose number goes in x16.

(def message (label))
(def again (label))
(def leave (label))

(def program
  (list (data message 1 (string->bytes "hello\n"))
        ; The first letter becomes a capital, in memory that must therefore be writable.
        (address 1 message)
        (movz 3 72 0)
        (store-8 3 1 0)
        (movz 19 3 0)
        again
        (movz 0 1 0)            ; stdout
        (address 1 message)     ; A system call may change x1.
        (movz 2 6 0)
        (movz 16 4 0)           ; write
        (supervisor-call 0x80)
        (subtract-immediate-flags 19 19 1)
        (branch-if condition-not-equal again)
        (movz 0 7 0)
        (branch leave)
        (movz 0 1 0)            ; Skipped.
        leave
        (movz 16 1 0)           ; exit
        (supervisor-call 0x80)))

(def main
  (fn [kernel arguments]
    (write-file kernel (first arguments) (mach-o-executable (assemble 'macos (list program))))))
