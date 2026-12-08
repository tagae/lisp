; Writes an arm64 macOS executable to the path that is the first argument, by hand: it writes
; `Hello` three times and exits with status 7. Loaded after the prelude, the assembler and the
; Mach-O writer.
;
; It is small, but needs what any program does: code that reads and writes its data, a loop, a
; forward branch, and system calls, whose number goes in x16.

(def program (assembly))
(def message (label))
(def again (label))
(def leave (label))

(place-data! program message)
(buffer-add-string! (assembly-data program) "hello\n")

; The first letter becomes a capital, in memory that must therefore be writable.
(address! program 1 message)
(movz! program 3 72 0)
(store-byte! program 3 1 0)

(movz! program 19 3 0)
(place! program again)
(movz! program 0 1 0)            ; stdout
(address! program 1 message)     ; A system call may change x1.
(movz! program 2 6 0)
(movz! program 16 4 0)           ; write
(supervisor-call! program 0x80)
(subtract-immediate-flags! program 19 19 1)
(branch-if! program condition-not-equal again)

(movz! program 0 7 0)
(branch! program leave)
(movz! program 0 1 0)            ; Skipped.
(place! program leave)
(movz! program 16 1 0)           ; exit
(supervisor-call! program 0x80)

(write-file (first (arguments)) (macho-executable program))
