; The runtime: the primitives that compiled code does not have inline, written in Lisp-0 with the
; compile-only primitives. The interpreter has them in C, and never loads this file. It comes after
; the prelude and the part that is the system's.
;
; Each succeeds completely or reports an error and exits, with the same message and status as the
; interpreter gives, and checks its operands in the same order.
;
; An address is a fixnum. The bytes of a bytevector or a string start 8 after its address.

(def runtime-bytes-address (fn (object) (+ (address-of object) 8)))

; Reports an error and exits. It makes the system call itself: `write` reports its failures here.
(def runtime-fail
  (fn (status message)
    (let ((text (string->bytes message)))
      (do (syscall runtime-write-call 2 (runtime-bytes-address text) (bytes-length text) 0 0 0)
          (exit status)))))

(def runtime-cannot-read (fn () (runtime-fail 40 "error: cannot read file\n")))
(def runtime-cannot-write (fn () (runtime-fail 41 "error: cannot write file\n")))
(def runtime-out-of-range (fn () (runtime-fail 35 "error: value out of range\n")))

; Symbols. The table has every symbol, by its name.

(def runtime-symbols (table))

; The symbol holds a copy of the name, which only `symbol-name` gives.
(def runtime-new-symbol
  (fn (name)
    (let ((copy (bytes->string (string->bytes name) (string-length name))))
      (let ((new (make-symbol copy)))
        (do (table-set! runtime-symbols copy new)
            new)))))

(def symbol
  (fn (name)
    (or (table-get runtime-symbols name) (runtime-new-symbol name))))

; `t` exists from the start.
(table-set! runtime-symbols (symbol-name t) t)

; Exit and output.

(def exit
  (fn (status)
    (do (if (or (< status 0) (< 255 status)) (runtime-out-of-range))
        (syscall runtime-exit-call status 0 0 0 0 0))))

; Writes `length` bytes from the address on, in as many calls as it takes. Gives `nil` when it fails
; and `t` when it has written them all.
(def runtime-write-all
  (fn (descriptor address length)
    (if (< 0 length)
        (let ((count (syscall runtime-write-call descriptor address length 0 0 0)))
          (and (< 0 count)
               (runtime-write-all descriptor (+ address count) (- length count))))
        t)))

(def write
  (fn (stream data)
    (do (if (or (< stream 1) (< 2 stream)) (runtime-out-of-range))
        (if (not (runtime-write-all stream (runtime-bytes-address data) (bytes-length data)))
            (runtime-fail 42 "error: write failed\n")))))

; Files.

(def runtime-holds-nul?
  (fn (name i)
    (and (< i (string-length name))
         (or (identical? (string-byte name i) 0)
             (runtime-holds-nul? name (+ i 1))))))

; The name as the system wants it, with a NUL at its end, or `nil`: a name with a NUL names no file.
(def runtime-path
  (fn (name)
    (if (not (runtime-holds-nul? name 0))
        (let ((path (bytes (+ (string-length name) 1))))
          (do (string-copy! name path 0)
              path)))))

(def runtime-read-from
  (fn (descriptor data chunk)
    (let ((count (syscall runtime-read-call descriptor (runtime-bytes-address chunk)
                          (bytes-length chunk) 0 0 0)))
      (cond ((< count 0) (runtime-cannot-read))
            ((identical? count 0)
             (do (syscall runtime-close-call descriptor 0 0 0 0 0)
                 (buffer->bytes data)))
            (t (do (buffer-add-prefix! data chunk count)
                   (runtime-read-from descriptor data chunk)))))))

(def read-file
  (fn (name)
    (let ((path (runtime-path name)))
      (do (if (not path) (runtime-cannot-read))
          (let ((descriptor (runtime-open (runtime-bytes-address path) 0 0)))
            (do (if (< descriptor 0) (runtime-cannot-read))
                (runtime-read-from descriptor (buffer) (bytes 65536))))))))

; The file is created with mode 0755, so that an executable can be run.
(def runtime-write-to
  (fn (descriptor data)
    (do (if (< descriptor 0) (runtime-cannot-write))
        (if (not (runtime-write-all descriptor (runtime-bytes-address data) (bytes-length data)))
            (runtime-cannot-write))
        (if (< (syscall runtime-close-call descriptor 0 0 0 0 0) 0)
            (runtime-cannot-write)))))

; Both operands are checked before the file is touched.
(def write-file
  (fn (name data)
    (let ((name-length (string-length name))
          (data-length (bytes-length data))
          (path (runtime-path name)))
      (do (if (not path) (runtime-cannot-write))
          (runtime-write-to
            (runtime-open (runtime-bytes-address path) runtime-write-flags 493)
            data)))))

; Arguments, those after `--` on the command line.

; The address of the argument i.
(def runtime-argument
  (fn (i) (load-word (+ (argument-vector) (* 8 i)))))

(def runtime-argument-length
  (fn (address length)
    (if (identical? (load-byte (+ address length)) 0)
        length
        (runtime-argument-length address (+ length 1)))))

(def runtime-copy-argument
  (fn (address text i)
    (if (< i (bytes-length text))
        (let ((byte (load-byte (+ address i))))
          (do (if (< 127 byte) (runtime-fail 10 "error: non-ASCII byte\n"))
              (bytes-set! text i byte)
              (runtime-copy-argument address text (+ i 1))))
        (bytes->string text (bytes-length text)))))

(def runtime-argument-string
  (fn (address)
    (runtime-copy-argument address (bytes (runtime-argument-length address 0)) 0)))

(def runtime-dashes?
  (fn (address)
    (and (identical? (load-byte address) 45)
         (identical? (load-byte (+ address 1)) 45)
         (identical? (load-byte (+ address 2)) 0))))

; The index of the first argument after the first `--`, from the index i on.
(def runtime-first-argument
  (fn (i)
    (cond ((>= i (argument-count)) i)
          ((runtime-dashes? (runtime-argument i)) (+ i 1))
          (t (runtime-first-argument (+ i 1))))))

(def runtime-arguments-from
  (fn (start end list)
    (if (< start end)
        (runtime-arguments-from
          start
          (- end 1)
          (pair (runtime-argument-string (runtime-argument (- end 1))) list))
        list)))

(def arguments
  (fn () (runtime-arguments-from (runtime-first-argument 1) (argument-count) nil)))
