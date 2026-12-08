; The ELF writer: a static executable for arm64 Linux, from a linked assembly. No object files, no
; sections, no interpreter and no libraries.
;
; Two segments are loaded: the headers and the code, readable and executable, from the start of the
; file, and the data, readable and writable. Each is aligned to 64 KB, in the file as in memory,
; which suits kernels with pages of 4, 16 and 64 KB. A third header asks for a stack that cannot be
; executed. The entry point is the first instruction.

(def elf-base 0x400000)
(def elf-alignment 0x10000)
(def elf-header-length 64)
(def elf-program-header-length 56)
; The headers of the file, rounded up for the code to start at.
(def elf-code-offset (align-up (+ elf-header-length (* 3 elf-program-header-length)) 16))

(def elf-header!
  (fn (file entry)
    (do (buffer-push! file 127)
        (buffer-add-string! file "ELF")
        (buffer-push! file 2) ; 64 bits,
        (buffer-push! file 1) ; least significant byte first,
        (buffer-push! file 1) ; version 1.
        (emit-zeros! file 9)
        (emit-16! file 2) ; An executable
        (emit-16! file 183) ; for arm64.
        (emit-32! file 1)
        (emit-64! file entry)
        (emit-64! file elf-header-length) ; Where the program headers are.
        (emit-64! file 0) ; No section headers.
        (emit-32! file 0)
        (emit-16! file elf-header-length)
        (emit-16! file elf-program-header-length)
        (emit-16! file 3)
        (emit-16! file 0)
        (emit-16! file 0)
        (emit-16! file 0))))

(def elf-program-header!
  (fn (file kind flags offset address length alignment)
    (do (emit-32! file kind)
        (emit-32! file flags)
        (emit-64! file offset)
        (emit-64! file address)
        (emit-64! file address)
        (emit-64! file length)
        (emit-64! file length)
        (emit-64! file alignment))))

; The executable, as a bytevector. It links the assembly, which can therefore be written only once.
(def elf-executable
  (fn (assembly)
    (let ((code (assembly-code assembly))
          (data (assembly-data assembly))
          (file (buffer)))
      (let ((text-length (+ elf-code-offset (buffer-length code))))
        (let ((data-offset (align-up text-length elf-alignment)))
          (do (link! assembly (+ elf-base elf-code-offset) (+ elf-base data-offset))
              (elf-header! file (+ elf-base elf-code-offset))
              ; Loaded, readable and executable: PT_LOAD, R and X.
              (elf-program-header! file 1 5 0 elf-base text-length elf-alignment)
              ; Loaded, readable and writable.
              (elf-program-header! file 1 6 data-offset (+ elf-base data-offset)
                                   (buffer-length data) elf-alignment)
              ; PT_GNU_STACK: the stack is readable and writable.
              (elf-program-header! file 0x6474E551 6 0 0 0 16)
              (emit-zeros! file (- elf-code-offset (buffer-length file)))
              (buffer-add-bytes! file (buffer->bytes code))
              (emit-zeros! file (- data-offset (buffer-length file)))
              (buffer-add-bytes! file (buffer->bytes data))
              (buffer->bytes file)))))))
