; Writes an arm64 Linux executable to the path that is the first argument, by hand: it writes
; `Hello` three times and exits with status 7. Loaded after the prelude, the assembler, the
; instructions of ARM64 and the ELF writer.
;
; It is check/arm64/hello-mach-o.lisp with the system calls of Linux: the number goes in x8.

(def message (label))
(def again (label))
(def leave (label))

(def program
  (list (data message 1 (string->bytes "hello\n"))
        (address 1 message)
        (movz 3 72 0)
        (store-8 3 1 0)
        (movz 19 3 0)
        again
        (movz 0 1 0)            ; stdout
        (address 1 message)
        (movz 2 6 0)
        (movz 8 64 0)           ; write
        (supervisor-call 0)
        (subtract-immediate-flags 19 19 1)
        (branch-if condition-not-equal again)
        (movz 0 7 0)
        (branch leave)
        (movz 0 1 0)            ; Skipped.
        leave
        (movz 8 94 0)           ; exit_group
        (supervisor-call 0)))

(def main
  (fn [kernel arguments]
    (write-file kernel (first arguments) (elf-executable (assemble 'linux (list program))))))
