; The Mach-O writer: an executable for arm64 macOS, from a linked assembly, with no help from any
; tool.
;
; The file is three segments, each aligned to the 16 KB pages of the machine, after the 4 GB
; __PAGEZERO that catches null pointers and takes no room in the file:
;
;   __TEXT      the header, the load commands and the code: readable and executable
;   __DATA      the data: readable and writable
;   __LINKEDIT  the signature, without which arm64 macOS runs nothing
;
; The kernel loads an executable only through dyld, so the file names it. It also links libSystem
; and has a UUID: dyld stops a program built for a recent SDK that lacks either. It imports nothing:
; the code makes its system calls itself. The entry point is the first instruction, which dyld calls
; as a C `main`. The kernel kills an executable that is not position-independent.
;
; The signature is ad hoc, which needs no certificate: a hash of each 4 KB of the file up to where
; the signature starts. Nothing in the file depends on the time, the path or the machine.

(def macho-base 0x100000000)
(def macho-page 0x4000)
(def signature-page 4096)
(def signature-identifier "lisp")
; Magic, version and the like of a code directory: the length of its fixed part.
(def directory-header 88)

; The signature is the 20 bytes of the blob around it, the code directory, the identifier and a hash
; of 32 bytes for each page before it.
(def signature-length
  (fn (limit)
    (+ (+ 20 directory-header)
       (+ (+ (string-length signature-identifier) 1)
          (* 32 (quotient (+ limit (- signature-page 1)) signature-page))))))

; Where everything is, as a vector of the offset of the code in the file, its length, the length of
; __TEXT, the length of the data, the length of __DATA, the offset of __LINKEDIT and the length of
; the signature.
(def macho-layout
  (fn (code-offset code-length data-length)
    (let ((layout (vector 7))
          (text (align-up (+ code-offset code-length) macho-page))
          (data (align-up (if (< 0 data-length) data-length 1) macho-page)))
      (do (vector-set! layout 0 code-offset)
          (vector-set! layout 1 code-length)
          (vector-set! layout 2 text)
          (vector-set! layout 3 data-length)
          (vector-set! layout 4 data)
          (vector-set! layout 5 (+ text data))
          (vector-set! layout 6 (signature-length (+ text data)))
          layout))))
(def code-offset-of (fn (layout) (vector-get layout 0)))
(def code-length-of (fn (layout) (vector-get layout 1)))
(def text-length-of (fn (layout) (vector-get layout 2)))
(def data-length-of (fn (layout) (vector-get layout 3)))
(def data-segment-of (fn (layout) (vector-get layout 4)))
(def linkedit-of (fn (layout) (vector-get layout 5)))
(def signature-length-of (fn (layout) (vector-get layout 6)))

; Load commands. Each starts with its kind and its length.

(def command!
  (fn (buffer kind length)
    (do (emit-32! buffer kind)
        (emit-32! buffer length))))

; A name in a field of `width` bytes, filled up with zeros.
(def emit-name!
  (fn (buffer name width)
    (do (buffer-add-string! buffer name)
        (emit-zeros! buffer (- width (string-length name))))))

; Protections.
(def no-access 0)
(def read-execute 5)
(def read-write 3)
(def read-only 1)

(def segment!
  (fn (buffer name address size offset length protection sections)
    (do (command! buffer 0x19 (+ 72 (* 80 sections)))
        (emit-name! buffer name 16)
        (emit-64! buffer address)
        (emit-64! buffer size)
        (emit-64! buffer offset)
        (emit-64! buffer length)
        (emit-32! buffer protection)
        (emit-32! buffer protection)
        (emit-32! buffer sections)
        (emit-32! buffer 0))))

; A section of the segment that was just written. `alignment` is a power of two.
(def section!
  (fn (buffer name segment address size offset alignment flags)
    (do (emit-name! buffer name 16)
        (emit-name! buffer segment 16)
        (emit-64! buffer address)
        (emit-64! buffer size)
        (emit-32! buffer offset)
        (emit-32! buffer alignment)
        (emit-32! buffer 0)
        (emit-32! buffer 0)
        (emit-32! buffer flags)
        (emit-zeros! buffer 12))))

(def segments!
  (fn (buffer layout)
    (let ((text (text-length-of layout))
          (linkedit (linkedit-of layout)))
      (do (segment! buffer "__PAGEZERO" 0 macho-base 0 0 no-access 0)
          (segment! buffer "__TEXT" macho-base text 0 text read-execute 1)
          (section! buffer "__text" "__TEXT"
                    (+ macho-base (code-offset-of layout))
                    (code-length-of layout)
                    (code-offset-of layout)
                    2
                    0x80000400) ; Instructions, and nothing else.
          (segment! buffer "__DATA" (+ macho-base text) (data-segment-of layout)
                    text (data-segment-of layout) read-write 1)
          (section! buffer "__data" "__DATA"
                    (+ macho-base text)
                    (data-length-of layout)
                    text
                    3
                    0)
          (segment! buffer "__LINKEDIT"
                    (+ macho-base linkedit)
                    (align-up (signature-length-of layout) macho-page)
                    linkedit
                    (signature-length-of layout)
                    read-only
                    0)))))

; The symbol tables, which are empty.
(def symbol-tables!
  (fn (buffer linkedit)
    (do (command! buffer 0x2 24) ; LC_SYMTAB
        (emit-32! buffer linkedit)
        (emit-32! buffer 0)
        (emit-32! buffer linkedit)
        (emit-32! buffer 0)
        (command! buffer 0xB 80) ; LC_DYSYMTAB
        (emit-zeros! buffer 72))))

(def load-dylinker!
  (fn (buffer)
    (do (command! buffer 0xE 32) ; LC_LOAD_DYLINKER
        (emit-32! buffer 12) ; Where the name is in the command.
        (emit-name! buffer "/usr/lib/dyld" 20))))

(def load-libsystem!
  (fn (buffer)
    (do (command! buffer 0xC 56) ; LC_LOAD_DYLIB
        (emit-32! buffer 24) ; Where the name is in the command.
        (emit-32! buffer 2)
        (emit-32! buffer 0x10000) ; Current and compatibility versions: 1.0.0.
        (emit-32! buffer 0x10000)
        (emit-name! buffer "/usr/lib/libSystem.B.dylib" 32))))

; An identity, the same for every executable.
(def uuid!
  (fn (buffer)
    (do (command! buffer 0x1B 24) ; LC_UUID
        (emit-name! buffer "lisp executable." 16))))

(def build-version!
  (fn (buffer)
    (do (command! buffer 0x32 24) ; LC_BUILD_VERSION
        (emit-32! buffer 1) ; macOS
        (emit-32! buffer 0xB0000) ; The oldest version: 11.0, the first for arm64.
        (emit-32! buffer 0xB0000) ; The SDK's version.
        (emit-32! buffer 0))))

(def entry-point!
  (fn (buffer offset)
    (do (command! buffer 0x80000028 24) ; LC_MAIN
        (emit-64! buffer offset)
        (emit-64! buffer 0)))) ; The default stack size.

(def code-signature!
  (fn (buffer offset length)
    (do (command! buffer 0x1D 16) ; LC_CODE_SIGNATURE
        (emit-32! buffer offset)
        (emit-32! buffer length))))

(def load-commands
  (fn (layout)
    (let ((commands (buffer)))
      (do (segments! commands layout)
          (symbol-tables! commands (linkedit-of layout))
          (load-dylinker! commands)
          (uuid! commands)
          (build-version! commands)
          (entry-point! commands (code-offset-of layout))
          (load-libsystem! commands)
          (code-signature! commands (linkedit-of layout) (signature-length-of layout))
          commands))))
(def load-command-count 12)

(def header!
  (fn (buffer commands-length)
    (do (emit-32! buffer 0xFEEDFACF) ; A 64-bit Mach-O.
        (emit-32! buffer 0x100000C) ; arm64
        (emit-32! buffer 0)
        (emit-32! buffer 2) ; An executable.
        (emit-32! buffer load-command-count)
        (emit-32! buffer commands-length)
        (emit-32! buffer 0x200085) ; No undefined symbols, for dyld, two-level, relocatable.
        (emit-32! buffer 0))))

; The signature. Its numbers are most significant byte first.

(def emit-big-32!
  (fn (buffer n)
    (do (buffer-push! buffer (bit-and (shift-right n 24) 255))
        (buffer-push! buffer (bit-and (shift-right n 16) 255))
        (buffer-push! buffer (bit-and (shift-right n 8) 255))
        (buffer-push! buffer (bit-and n 255)))))
(def emit-big-64!
  (fn (buffer n)
    (do (emit-big-32! buffer (shift-right n 32))
        (emit-big-32! buffer (bit-and n 0xFFFFFFFF)))))

; One hash for each page of the first `limit` bytes of the file, the last one maybe short.
(def page-hashes!
  (fn (file at limit)
    (if (< at limit)
        (let ((length (if (< (- limit at) signature-page) (- limit at) signature-page)))
          (do (buffer-add-bytes! file (sha256 (buffer-storage file) at length))
              (page-hashes! file (+ at signature-page) limit))))))

; Appends the signature of what the buffer holds: a blob of one blob, the code directory.
(def sign!
  (fn (file layout)
    (let ((limit (buffer-length file))
          (name-length (+ (string-length signature-identifier) 1))
          (length (signature-length-of layout)))
      (do (emit-big-32! file 0xFADE0CC0) ; A blob of blobs,
          (emit-big-32! file length)
          (emit-big-32! file 1) ; of one,
          (emit-big-32! file 0) ; which is the code directory,
          (emit-big-32! file 20) ; here.
          (emit-big-32! file 0xFADE0C02) ; A code directory.
          (emit-big-32! file (- length 20))
          (emit-big-32! file 0x20400) ; Version.
          (emit-big-32! file 2) ; Ad hoc.
          (emit-big-32! file (+ directory-header name-length)) ; Where the hashes are.
          (emit-big-32! file directory-header) ; Where the identifier is.
          (emit-big-32! file 0) ; No special hashes,
          (emit-big-32! file (quotient (+ limit (- signature-page 1)) signature-page))
          (emit-big-32! file limit)
          (buffer-push! file 32) ; The size of a hash,
          (buffer-push! file 2) ; which is SHA-256.
          (buffer-push! file 0)
          (buffer-push! file 12) ; The size of a page, as a power of two.
          (emit-zeros! file 24)
          (emit-big-64! file 0) ; __TEXT: where it is in the file,
          (emit-big-64! file (text-length-of layout)) ; its length,
          (emit-big-64! file 1) ; and that it is the main executable's.
          (buffer-add-string! file signature-identifier)
          (buffer-push! file 0)
          (page-hashes! file 0 limit)))))

; Pads the buffer with zeros to the length `end`.
(def pad-to!
  (fn (buffer end) (emit-zeros! buffer (- end (buffer-length buffer)))))

; The executable, as a bytevector. It links the assembly, which can therefore be written only once.
(def macho-executable
  (fn (assembly)
    (let ((code (assembly-code assembly))
          (data (assembly-data assembly)))
      (let ((commands-length
              (buffer-length (load-commands (macho-layout 0 0 0)))))
        (let ((layout (macho-layout (align-up (+ 32 commands-length) 16)
                                    (buffer-length code)
                                    (buffer-length data)))
              (file (buffer)))
          (do (link! assembly
                     (+ macho-base (code-offset-of layout))
                     (+ macho-base (text-length-of layout)))
              (header! file commands-length)
              (buffer-add-bytes! file (buffer->bytes (load-commands layout)))
              (pad-to! file (code-offset-of layout))
              (buffer-add-bytes! file (buffer->bytes code))
              (pad-to! file (text-length-of layout))
              (buffer-add-bytes! file (buffer->bytes data))
              (pad-to! file (linkedit-of layout))
              (sign! file layout)
              (buffer->bytes file)))))))
