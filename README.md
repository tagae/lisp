A self-hosting functional Lisp whose compiler is written in itself and emits ARM64 Linux and macOS
executables directly. See [DESIGN.md](DESIGN.md) for the objectives and the design, and
[NAMING.md](NAMING.md) for the choice of a name.

The interpreter runs Lisp-0 programs (`build/gcc/interpreter file... [-- argument...]`). Of the
compiler there are the library that it is written with, the assembler and the macOS file writer.


Layout
------

* `interpreter/`: the bootstrap interpreter for Lisp-0, in strict C99
* `compiler/`: the compiler, in Lisp-0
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
