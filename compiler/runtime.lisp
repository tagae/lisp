; The runtime: the primitives that compiled code does not have inline, written in Lisp-0 with those
; that only compiled code has. The interpreter has them in C, and never loads this file. It comes
; after the prelude and the part that is the system's.
;
; Each succeeds completely or reports an error and exits, with the same message and status as the
; interpreter gives, and checks its operands in the same order. `kernel` is what the system and the
; memory are reached with: `runtime-start` gets it, and what needs it is given it. Whatever is given
; something else fails with `wrong type`, since even reporting an error takes the kernel.
;
; An address is a fixnum. The bytes of a bytevector or a string start 8 after its address.

(def runtime-bytes-address (fn [object] (+ (address-of object) 8)))

; Reports an error and exits. It makes the system call itself: `write` reports its failures here.
(def runtime-fail
  (fn [kernel status message]
    (let [text (string->bytes message)]
      (syscall kernel runtime-write-call 2 (runtime-bytes-address text) (bytes-length text) 0 0 0)
      (exit kernel status))))

(def runtime-cannot-read (fn [kernel] (runtime-fail kernel 39 "error: cannot read file\n")))
(def runtime-cannot-write (fn [kernel] (runtime-fail kernel 40 "error: cannot write file\n")))
(def runtime-out-of-range (fn [kernel] (runtime-fail kernel 35 "error: value out of range\n")))

; Symbols. The table has every symbol, by its name.

(def runtime-symbols (table))

; The symbol holds a copy of the name, which only `symbol-name` gives.
(def runtime-new-symbol
  (fn [name]
    (let [copy (bytes->string (string->bytes name) (string-length name))
          new (make-symbol copy)]
      (table-set! runtime-symbols copy new)
      new)))

(def symbol
  (fn [name]
    (or (table-get runtime-symbols name) (runtime-new-symbol name))))

; `t` exists from the start.
(table-set! runtime-symbols (symbol-name t) t)

; Exit and output.

(def exit
  (fn [kernel status]
    (if (or (< status 0) (< 255 status)) (runtime-out-of-range kernel))
    (syscall kernel runtime-exit-call status 0 0 0 0 0)))

; Writes `length` bytes from the address on, in as many calls as it takes. Gives `nil` when it fails
; and `t` when it has written them all.
(def runtime-write-all
  (fn [kernel descriptor address length]
    (if (< 0 length)
        (let [count (syscall kernel runtime-write-call descriptor address length 0 0 0)]
          (and (< 0 count)
               (runtime-write-all kernel descriptor (+ address count) (- length count))))
        t)))

(def write
  (fn [kernel stream data]
    (argument-count kernel) ; Fails unless it is the kernel, even if there is nothing to write.
    (if (or (< stream 1) (< 2 stream)) (runtime-out-of-range kernel))
    (if (not (runtime-write-all kernel stream (runtime-bytes-address data) (bytes-length data)))
        (runtime-fail kernel 41 "error: write failed\n"))))

; Files.

(def runtime-holds-nul?
  (fn [name i]
    (and (< i (string-length name))
         (or (identical? (string-byte name i) 0)
             (runtime-holds-nul? name (+ i 1))))))

; The name as the system wants it, with a NUL at its end, or `nil`: a name with a NUL names no file.
(def runtime-path
  (fn [name]
    (if (not (runtime-holds-nul? name 0))
        (let [path (bytes (+ (string-length name) 1))]
          (string-copy! name path 0)
          path))))

(def runtime-read-from
  (fn [kernel descriptor data chunk]
    (let [count (syscall kernel runtime-read-call descriptor (runtime-bytes-address chunk)
                         (bytes-length chunk) 0 0 0)]
      (cond ((< count 0) (runtime-cannot-read kernel))
            ((identical? count 0)
             (syscall kernel runtime-close-call descriptor 0 0 0 0 0)
             (buffer->bytes data))
            (t (buffer-add-prefix! data chunk count)
               (runtime-read-from kernel descriptor data chunk))))))

(def read-file
  (fn [kernel name]
    (let [path (runtime-path name)]
      (if (not path) (runtime-cannot-read kernel))
      (let [descriptor (runtime-open kernel (runtime-bytes-address path) 0 0)]
        (if (< descriptor 0) (runtime-cannot-read kernel))
        (runtime-read-from kernel descriptor (buffer) (bytes 65536))))))

; The file is created with mode 0755, so that an executable can be run.
(def runtime-write-to
  (fn [kernel descriptor data]
    (if (< descriptor 0) (runtime-cannot-write kernel))
    (if (not (runtime-write-all kernel descriptor (runtime-bytes-address data) (bytes-length data)))
        (runtime-cannot-write kernel))
    (if (< (syscall kernel runtime-close-call descriptor 0 0 0 0 0) 0)
        (runtime-cannot-write kernel))))

; The operands are checked before the file is touched.
(def write-file
  (fn [kernel name data]
    (let [name-length (string-length name)
          data-length (bytes-length data)
          path (runtime-path name)]
      (if (not path) (runtime-cannot-write kernel))
      (runtime-write-to
        kernel
        (runtime-open kernel (runtime-bytes-address path) runtime-write-flags 493)
        data))))

; Arguments, those after `--` on the command line.

; The address of the argument i.
(def runtime-argument
  (fn [kernel i] (load-word kernel (+ (argument-vector kernel) (* 8 i)))))

(def runtime-argument-length
  (fn [kernel address length]
    (if (identical? (load-byte kernel (+ address length)) 0)
        length
        (runtime-argument-length kernel address (+ length 1)))))

(def runtime-copy-argument
  (fn [kernel address text i]
    (if (< i (bytes-length text))
        (let [byte (load-byte kernel (+ address i))]
          (if (< 127 byte) (runtime-fail kernel 10 "error: non-ASCII byte\n"))
          (bytes-set! text i byte)
          (runtime-copy-argument kernel address text (+ i 1)))
        (bytes->string text (bytes-length text)))))

(def runtime-argument-string
  (fn [kernel address]
    (runtime-copy-argument kernel address (bytes (runtime-argument-length kernel address 0)) 0)))

(def runtime-dashes?
  (fn [kernel address]
    (and (identical? (load-byte kernel address) 45)
         (identical? (load-byte kernel (+ address 1)) 45)
         (identical? (load-byte kernel (+ address 2)) 0))))

; The index of the first argument after the first `--`, from the index i on.
(def runtime-first-argument
  (fn [kernel i]
    (cond ((>= i (argument-count kernel)) i)
          ((runtime-dashes? kernel (runtime-argument kernel i)) (+ i 1))
          (t (runtime-first-argument kernel (+ i 1))))))

(def runtime-arguments-from
  (fn [kernel start end list]
    (if (< start end)
        (runtime-arguments-from
          kernel
          start
          (- end 1)
          (pair (runtime-argument-string kernel (runtime-argument kernel (- end 1))) list))
        list)))

; What an executable calls once the top-level forms of the program have run.
(def runtime-start
  (fn [kernel]
    (let [arguments (runtime-arguments-from
                      kernel
                      (runtime-first-argument kernel 1)
                      (argument-count kernel)
                      nil)]
      (main kernel arguments))))
