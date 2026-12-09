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
* `check/`: the checks that `make test` runs, and `check/intellij`, which it leaves out
* `tools/`: `tcc`, which builds the C compiler of that name from source, `lisp0-mode.el`, an Emacs
  major mode for Lisp-0, and `intellij/`, the IntelliJ IDEA plugin for Lisp-0, in Java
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

`make compiler` builds `build/lc` for the system it runs on. `compiler/build` compiles a program with
it, putting the library and the runtime before the program's own files:

```shell
compiler/build -c build/lc macos hello hello.lisp
```


Editor support
--------------

`tools/intellij/` holds a plugin for IntelliJ IDEA: highlighting, brace matching, folding,
commenting, and the errors that the reader reports (a stray parenthesis, a bad escape, an integer
out of range). It builds against the IDE that is installed, with the Java that the IDE carries, so
it needs neither Gradle nor a download:

```shell
make plugin         # build/intellij/lisp0.zip
tools/intellij/run  # an IDE of its own, with the plugin, that opens this repository
make check-plugin   # its lexer and parser against the compiler's errors, with no IDE window
```

`tools/intellij/run` leaves your IDE's settings and plugins alone. To use the plugin in your own IDE
instead, install `lisp0.zip` from Settings | Plugins | the gear | Install Plugin from Disk. Either
way nothing is published. `IDEA=<dir with lib and jbr>` names an IDE other than the one in
`/Applications`. Another plugin that claims `*.lisp` takes the files from this one, until
Settings | Editor | File Types says otherwise.
