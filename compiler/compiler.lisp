; The compiler. Its command line, after `--`, is the system to compile for, `macos` or `linux`, the
; executable to write and the sources of the program, which are compiled as one:
;
;   -- macos|linux output file...
;
; A program is made of the prelude, the runtime and then its own files, whatever the system. The
; compiler puts the definitions of the system's constants before them. It finds what is wrong in a
; source and reports it as running the program would, before it writes anything.
;
; The code that it generates is the architecture's, in the directory of its name, which the build
; chose (see build). Of that directory this file uses `generate-top-level`, `emit-start-up`,
; `emit-main`, `emit-routines` and `system-constants`; the writers of executables use `elf-machine`,
; and `link` uses `reference-bits`.

(def parameter-names '(a b c d e f g h))

(def take
  (fn [list count]
    (if (< 0 count) (pair (first list) (take (rest list) (- count 1))))))

; The definition of an inline primitive as a function, for when it is passed around: its body is a
; call of itself, which is generated inline.
(def primitive-definition
  (fn [entry]
    (let [name (first entry)
          parameters (take parameter-names (second entry))]
      (list 'def name (list 'fn (pair bracket parameters) (pair name parameters))))))

(def constant-definitions
  (fn [target]
    (map (fn [entry]
           (list 'def
                 (first entry)
                 (if (identical? target 'macos) (second entry) (third entry))))
         system-constants)))

; The executable, as a bytevector, of the forms of a program, which have passed the checks.
(def compile-program
  (fn [target forms]
    (let [program (append (map primitive-definition inline-primitives) forms)
          code (append (map generate-top-level program) (list (emit-main) (emit-routines)))
          assembly (assemble target (pair (emit-start-up) code))]
      (if (identical? target 'macos) (mach-o-executable assembly) (elf-executable assembly)))))

; What reports an error in the program being compiled: a function of its status and its message,
; which writes the line and exits with the status that running the program would give.
(def error-reporter
  (fn [kernel]
    (fn [status message]
      (print-error kernel "error: ")
      (print-error kernel message)
      (print-error kernel "\n")
      (exit kernel status))))

(def read-files
  (fn [kernel paths fail forms]
    (if paths
        (read-files kernel
                    (rest paths)
                    fail
                    (append forms (read-source (read-file kernel (first paths)) fail)))
        forms)))

(def usage
  (fn [kernel]
    (print-error kernel "usage: -- macos|linux output file...\n")
    (exit kernel 2)))

(def target-named
  (fn [kernel name]
    (cond ((string=? name "macos") 'macos)
          ((string=? name "linux") 'linux)
          (t (usage kernel)))))

(def main
  (fn [kernel arguments]
    (if (< (length arguments) 3) (usage kernel))
    (let [target (target-named kernel (first arguments))
          fail (error-reporter kernel)
          forms (read-files kernel
                            (rest (rest arguments))
                            fail
                            (constant-definitions target))
          error (check-program forms)]
      (if error (fail (first error) (second error)))
      (write-file kernel (second arguments) (compile-program target forms)))))
