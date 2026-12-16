; The part of the runtime that is macOS's: its system calls on files.

(def runtime-read-call 3)
(def runtime-write-call 4)
(def runtime-close-call 6)
(def runtime-exit-call 1)
; To write, creating the file or emptying it.
(def runtime-write-flags 0x601)
(def runtime-open
  (fn [kernel path flags mode] (syscall kernel 5 path flags mode 0 0 0)))
