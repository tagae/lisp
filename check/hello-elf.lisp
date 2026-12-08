; Writes an arm64 Linux executable to the path that is the first argument, by hand: it writes
; `Hello` three times and exits with status 7. Loaded after the prelude, the assembler and the ELF
; writer.
;
; It is check/hello-macho.lisp with the system calls of Linux: the number goes in x8.

(def program (assembly))
(def message (label))
(def again (label))
(def leave (label))

(place-data! program message)
(buffer-add-string! (assembly-data program) "hello\n")

(address! program 1 message)
(movz! program 3 72 0)
(store-byte! program 3 1 0)

(movz! program 19 3 0)
(place! program again)
(movz! program 0 1 0)            ; stdout
(address! program 1 message)
(movz! program 2 6 0)
(movz! program 8 64 0)           ; write
(supervisor-call! program 0)
(subtract-immediate-flags! program 19 19 1)
(branch-if! program condition-not-equal again)

(movz! program 0 7 0)
(branch! program leave)
(movz! program 0 1 0)            ; Skipped.
(place! program leave)
(movz! program 8 94 0)           ; exit_group
(supervisor-call! program 0)

(write-file (first (arguments)) (elf-executable program))
