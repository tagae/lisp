; The Mach-O writer: an executable for arm64 macOS, from an assembly, with no help from any tool.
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

(def mach-o-base 0x100000000)
(def mach-o-page 0x4000)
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
(def mach-o-layout
  (fn (code-offset code-length data-length)
    (let ((text (align-up (+ code-offset code-length) mach-o-page))
          (data (align-up (if (< 0 data-length) data-length 1) mach-o-page)))
      (list->vector (list code-offset
                          code-length
                          text
                          data-length
                          data
                          (+ text data)
                          (signature-length (+ text data)))))))
(def code-offset-of (fn (layout) (vector-get layout 0)))
(def code-length-of (fn (layout) (vector-get layout 1)))
(def text-length-of (fn (layout) (vector-get layout 2)))
(def data-length-of (fn (layout) (vector-get layout 3)))
(def data-segment-of (fn (layout) (vector-get layout 4)))
(def linkedit-of (fn (layout) (vector-get layout 5)))
(def signature-length-of (fn (layout) (vector-get layout 6)))

; Load commands. Each starts with its kind and its length.

(def command
  (fn (kind length) (list (little-32 kind) (little-32 length))))

; A name in a field of `width` bytes, filled up with zeros.
(def name-field
  (fn (name width) (padded (string->bytes name) width)))

; Protections.
(def no-access 0)
(def read-execute 5)
(def read-write 3)
(def read-only 1)

(def segment
  (fn (name address size offset length protection sections)
    (list (command 0x19 (+ 72 (* 80 sections)))
          (name-field name 16)
          (little-64 address)
          (little-64 size)
          (little-64 offset)
          (little-64 length)
          (little-32 protection)
          (little-32 protection)
          (little-32 sections)
          (little-32 0))))

; A section of the segment right before it. `alignment` is a power of two.
(def section
  (fn (name segment address size offset alignment flags)
    (list (name-field name 16)
          (name-field segment 16)
          (little-64 address)
          (little-64 size)
          (little-32 offset)
          (little-32 alignment)
          (little-32 0)
          (little-32 0)
          (little-32 flags)
          (bytes 12))))

(def segments
  (fn (layout)
    (let ((text (text-length-of layout))
          (linkedit (linkedit-of layout)))
      (list (segment "__PAGEZERO" 0 mach-o-base 0 0 no-access 0)
            (segment "__TEXT" mach-o-base text 0 text read-execute 1)
            (section "__text" "__TEXT"
                     (+ mach-o-base (code-offset-of layout))
                     (code-length-of layout)
                     (code-offset-of layout)
                     2
                     0x80000400) ; Instructions, and nothing else.
            (segment "__DATA" (+ mach-o-base text) (data-segment-of layout)
                     text (data-segment-of layout) read-write 1)
            (section "__data" "__DATA"
                     (+ mach-o-base text)
                     (data-length-of layout)
                     text
                     3
                     0)
            (segment "__LINKEDIT"
                     (+ mach-o-base linkedit)
                     (align-up (signature-length-of layout) mach-o-page)
                     linkedit
                     (signature-length-of layout)
                     read-only
                     0)))))

; The symbol tables, which are empty.
(def symbol-tables
  (fn (linkedit)
    (list (command 0x2 24) ; LC_SYMTAB
          (little-32 linkedit)
          (little-32 0)
          (little-32 linkedit)
          (little-32 0)
          (command 0xB 80) ; LC_DYSYMTAB
          (bytes 72))))

(def load-dylinker
  (fn ()
    (list (command 0xE 32) ; LC_LOAD_DYLINKER
          (little-32 12) ; Where the name is in the command.
          (name-field "/usr/lib/dyld" 20))))

(def load-libsystem
  (fn ()
    (list (command 0xC 56) ; LC_LOAD_DYLIB
          (little-32 24) ; Where the name is in the command.
          (little-32 2)
          (little-32 0x10000) ; Current and compatibility versions: 1.0.0.
          (little-32 0x10000)
          (name-field "/usr/lib/libSystem.B.dylib" 32))))

; An identity, the same for every executable.
(def uuid
  (fn ()
    (list (command 0x1B 24) ; LC_UUID
          (name-field "lisp executable." 16))))

(def build-version
  (fn ()
    (list (command 0x32 24) ; LC_BUILD_VERSION
          (little-32 1) ; macOS
          (little-32 0xB0000) ; The oldest version: 11.0, the first for arm64.
          (little-32 0xB0000) ; The SDK's version.
          (little-32 0))))

(def entry-point
  (fn (offset)
    (list (command 0x80000028 24) ; LC_MAIN
          (little-64 offset)
          (little-64 0)))) ; The default stack size.

(def code-signature
  (fn (offset length)
    (list (command 0x1D 16) ; LC_CODE_SIGNATURE
          (little-32 offset)
          (little-32 length))))

(def load-commands
  (fn (layout)
    (list (segments layout)
          (symbol-tables (linkedit-of layout))
          (load-dylinker)
          (uuid)
          (build-version)
          (entry-point (code-offset-of layout))
          (load-libsystem)
          (code-signature (linkedit-of layout) (signature-length-of layout)))))
(def load-command-count 12)

(def header
  (fn (commands-length)
    (list (little-32 0xFEEDFACF) ; A 64-bit Mach-O.
          (little-32 0x100000C) ; arm64
          (little-32 0)
          (little-32 2) ; An executable.
          (little-32 load-command-count)
          (little-32 commands-length)
          (little-32 0x200085) ; No undefined symbols, for dyld, two-level, relocatable.
          (little-32 0))))

; The signature. Its numbers are most significant byte first.

(def big-32
  (fn (n)
    (list (bit-and (shift-right n 24) 255)
          (bit-and (shift-right n 16) 255)
          (bit-and (shift-right n 8) 255)
          (bit-and n 255))))
(def big-64
  (fn (n) (list (big-32 (shift-right n 32)) (big-32 (bit-and n 0xFFFFFFFF)))))

; One hash for each page of the file from `at` on, the last one maybe short, after those in
; `hashes`, which are in reverse order.
(def page-hashes
  (fn (file at hashes)
    (let ((left (- (bytes-length file) at)))
      (if (< 0 left)
          (page-hashes file
                       (+ at signature-page)
                       (pair (sha256 file at (if (< left signature-page) left signature-page))
                             hashes))
          (reverse hashes)))))

; The signature of the file, which goes at its end: a blob of one blob, the code directory.
(def signature
  (fn (file layout)
    (let ((limit (bytes-length file))
          (name-length (+ (string-length signature-identifier) 1))
          (length (signature-length-of layout)))
      (list (big-32 0xFADE0CC0) ; A blob of blobs,
            (big-32 length)
            (big-32 1) ; of one,
            (big-32 0) ; which is the code directory,
            (big-32 20) ; here.
            (big-32 0xFADE0C02) ; A code directory.
            (big-32 (- length 20))
            (big-32 0x20400) ; Version.
            (big-32 2) ; Ad hoc.
            (big-32 (+ directory-header name-length)) ; Where the hashes are.
            (big-32 directory-header) ; Where the identifier is.
            (big-32 0) ; No special hashes,
            (big-32 (quotient (+ limit (- signature-page 1)) signature-page))
            (big-32 limit)
            32 ; The size of a hash,
            2 ; which is SHA-256.
            0
            12 ; The size of a page, as a power of two.
            (bytes 24)
            (big-64 0) ; __TEXT: where it is in the file,
            (big-64 (text-length-of layout)) ; its length,
            (big-64 1) ; and that it is the main executable's.
            (string->bytes signature-identifier)
            0
            (page-hashes file 0 nil)))))

; The executable of an assembly, as a bytevector.
(def mach-o-executable
  (fn (assembly)
    (let ((data (assembly-data assembly))
          (commands-length (bytes-length (binary->bytes (load-commands (mach-o-layout 0 0 0))))))
      (let ((layout (mach-o-layout (align-up (+ 32 commands-length) 16)
                                   (bytes-length (assembly-code assembly))
                                   (bytes-length data))))
        (let ((headers (binary->bytes (list (header commands-length) (load-commands layout))))
              (code (link assembly
                          (+ mach-o-base (code-offset-of layout))
                          (+ mach-o-base (text-length-of layout)))))
          (let ((signed (binary->bytes
                          (list (padded headers (code-offset-of layout))
                                (padded code (- (text-length-of layout) (code-offset-of layout)))
                                (padded data (data-segment-of layout))))))
            (binary->bytes (list signed (signature signed layout)))))))))
