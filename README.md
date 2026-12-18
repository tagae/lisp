A self-hosting functional Lisp whose compiler is written in itself and emits ARM64 Linux and macOS
executables directly. See [DESIGN.md](DESIGN.md) for the objectives and the design, and
[NAMING.md](NAMING.md) for the choice of a name.

The compiler compiles itself on arm64 macOS: the interpreter builds it, and it rebuilds itself byte
for byte. The Linux target is written but has not been run. The compiler accepts Lisp-0 only, and
what it emits never frees memory.


Layout
------

* `interpreter/`: the bootstrap interpreter for Lisp-0, in strict C99
* `compiler/`: the compiler, its library and the runtime of its executables, in Lisp-0
* `compiler/arm64/`: what is specific to ARM64: the instructions, the code generator and the
  start-up and system calls of the executables
* `check/`: the checks that `make test` runs, among them specifications in Markdown, those of Lisp-0
  in `check/lisp0`
* `tools/`: `tcc`, which builds the C compiler of that name from source, and `emacs/lisp0-mode.el`,
  an Emacs major mode for Lisp-0
* `build/`: what is built, per C compiler (e.g., `build/tcc/interpreter`)
* `Makefile`: build rules


Building
--------

On arm64 Linux or arm64 macOS, with `make`, `git` and a C compiler (`gcc`, or clang as `gcc`):

```shell
make test
```

This builds the interpreter with every C compiler in `COMPILERS` (`gcc tcc` by default) and checks
each build. tcc is built first, from a pinned commit that `tools/tcc` fetches from GitHub: it builds
itself twice and the two must match, so it is the same tcc everywhere. `make test TCC=tcc` uses the
tcc of the system instead, and `make test COMPILERS=gcc` goes without tcc.


Compiling
---------

`make compiler` builds `build/lc` for the system and the architecture it runs on. `compiler/build`
compiles a program with it, putting the library and the runtime before the program's own files:

```shell
compiler/build -c build/lc macos hello hello.lisp
```

`compiler/build -a ARCH` chooses another architecture, one of the directories of `compiler/`, to
make a compiler for it with the interpreter.
