; The ELF writer: a static executable for Linux, from an assembly. No object files, no sections, no
; interpreter and no libraries. The machine that it is for is the architecture's: `elf-machine`.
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

(def elf-header
  (fn (entry)
    (list 127
          (string->bytes "ELF")
          2 ; 64 bits,
          1 ; least significant byte first,
          1 ; version 1.
          (bytes 9)
          (little-16 2) ; An executable
          (little-16 elf-machine) ; for this machine.
          (little-32 1)
          (little-64 entry)
          (little-64 elf-header-length) ; Where the program headers are.
          (little-64 0) ; No section headers.
          (little-32 0)
          (little-16 elf-header-length)
          (little-16 elf-program-header-length)
          (little-16 3)
          (little-16 0)
          (little-16 0)
          (little-16 0))))

(def elf-program-header
  (fn (kind flags offset address length alignment)
    (list (little-32 kind)
          (little-32 flags)
          (little-64 offset)
          (little-64 address)
          (little-64 address)
          (little-64 length)
          (little-64 length)
          (little-64 alignment))))

; The executable of an assembly, as a bytevector.
(def elf-executable
  (fn (assembly)
    (let ((data (assembly-data assembly)))
      (let ((text-length (+ elf-code-offset (bytes-length (assembly-code assembly)))))
        (let ((data-offset (align-up text-length elf-alignment)))
          (let ((headers
                  (binary->bytes
                    (list (elf-header (+ elf-base elf-code-offset))
                          ; Loaded, readable and executable: PT_LOAD, R and X.
                          (elf-program-header 1 5 0 elf-base text-length elf-alignment)
                          ; Loaded, readable and writable.
                          (elf-program-header 1 6 data-offset (+ elf-base data-offset)
                                              (bytes-length data) elf-alignment)
                          ; PT_GNU_STACK: the stack is readable and writable.
                          (elf-program-header 0x6474E551 6 0 0 0 16))))
                (code (link assembly (+ elf-base elf-code-offset) (+ elf-base data-offset))))
            (binary->bytes (list (padded headers elf-code-offset)
                                 (padded code (- data-offset elf-code-offset))
                                 data))))))))
