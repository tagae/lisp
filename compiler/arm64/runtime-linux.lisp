; The part of the runtime that is Linux's: its system calls on files.

(def runtime-read-call 63)
(def runtime-write-call 64)
(def runtime-close-call 57)
(def runtime-exit-call 94)
; To write, creating the file or emptying it.
(def runtime-write-flags 577)
; arm64 Linux has no `open`: `openat` relative to the working directory, -100, is the same.
(def runtime-open
  (fn [kernel path flags mode] (syscall kernel 56 -100 path flags mode 0 0)))
