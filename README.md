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
* `check/`: the checks that `make test` runs
* `build/`: what is built, per C compiler (e.g., `build/tcc/interpreter`)
* `Makefile`: build rules


Building
--------

On arm64 Linux or arm64 macOS, with `make`, `gcc` and `tcc`:

```shell
make test
```

This builds the interpreter with every C compiler in `COMPILERS` (`gcc tcc` by default) and checks
each build. On macOS, `gcc` is Apple's clang and `tcc` is not installed by default, so
`make test COMPILERS=gcc` builds without it.


Compiling
---------

`make compiler` builds `build/lc` for the system it runs on. A program is compiled together with the
library and the runtime, which are listed before its own files:

```shell
build/lc -- macos hello compiler/prelude.lisp compiler/runtime-macos.lisp compiler/runtime.lisp \
    hello.lisp
```
