Design
======

A self-hosting functional Lisp whose compiler is written in itself and emits ARM64 executables
directly.

This document is a list of what is still to decide and to build. Much of it still describes what is
built: that part is to move into the checks that `make test` runs, since a check cannot go out of
date. Once nothing is left to move, the document is gone. How those checks are to read is still open
(see [To design](#to-design)).


Objectives
----------

**What it is.** A functional language of the Lisp family: immutable data by default, persistent data
structures, composition over side effects. It is secure, with no ambient authority: a program can do
only what it was handed the means to do (see [Authority](#authority)). It draws on Clojure, Common
Lisp, Go, and the messages of Smalltalk and Slate, uses its own names, and is source-compatible with
none of them.

**Why self-hosting.**

* A compiler that compiles itself is the proof that the language is not a toy.
* Bootstrapping stays simple: a small C compiler such as tcc is enough to start the chain.
* Every byte between source and executable is under the project's control and can be understood.

**What comes with it.** A language reference, readable error messages and a one-command build from
source.

**Bootstrap goals.**

* **Self-hosting** — the compiler compiles its own source.
* **Toolchain-independent** — no C compiler, no assembler, no linker in the build: each stage
  compiles the next with nothing else. The only external dependency is a C compiler, to build the
  interpreter that starts the chain, plus the kernel (on macOS, also dyld and libSystem, which the
  kernel requires in every process: see [macOS](#macos)).
* **A minimal C interpreter** — the interpreter is the only part of the project that is not written
  in the language itself, so it is kept as small as possible. Whatever can be written in Lisp-0 is,
  and Lisp-0 has nothing the compiler can do without (see [The C interpreter](#the-c-interpreter)).
* **Native on macOS** — the compiler emits arm64 macOS executables as well as arm64 Linux ones, so
  that the whole chain runs on an Apple-silicon laptop with no container and no emulator (see
  [Target and host](#target-and-host)).

**The bootstrap comes first.** When a language feature conflicts with the bootstrap, the feature
gives way: it is simplified, moved to the second compiler, or dropped.

Everything is as simple and dumb as possible until the fixed point is reached. No optimization
passes, no intermediate representation, no cleverness.

**Language goals**, in the order they are built after the fixed point (see
[Milestones](#milestones)):

* garbage collection, macros and `eval`;
* a standard library with persistent collections, written in the full language. Since the compiler
  itself stays in Lisp-0, this library is the proof that the full language is not a toy;
* integers of any size, ratios, floats, and linear algebra fast enough for AI, machine learning and
  3D graphics, using the vector instructions of the CPU where there are any (see
  [To design](#to-design));
* conditions and restarts, as in Common Lisp: handlers run at the point of the error, without
  unwinding the stack, and can pick a restart;
* gradual typing: annotations are optional, checked at compile time where present, and untyped code
  stays valid;
* an optimizing compiler, at which point the performance of generated code becomes an objective;
* true parallelism: lightweight threads and channels running on several cores;
* simplicity and tooling in the spirit of Go: a small language, fast compiles, a formatter and a
  test runner, single static binaries;
* datoms and a Datomic-style database, as a library.

**Non-goals.**

* Source compatibility with Clojure, Scheme or Common Lisp.
* Windows, which cannot be targeted without the vendor's toolchain.
* Any target other than ARM64 Linux and ARM64 macOS before the standard library exists.
* Auditing the bootstrap below the C compiler. tcc is small enough.


To design
---------

Each of these is to be designed in a session of its own, and written down here before anything of it
is built.

**Checks that read as a specification.** The special forms and the primitives on values are stated
in specifications, `check/lisp0/forms.md` and `check/lisp0/values.md`: Markdown documents whose
examples `make test` runs on the interpreter and on the compiler (see `check/examples`). The other
checks are still code. Open: whether every check moves into such specifications, or the checks go
back to being code alone.

**Authority in the full language.** The rules of Lisp-0 hold (see [Authority](#authority)), with
narrower objects than the kernel to hand out: a directory, a file, a stream, a clock, a generator of
random numbers. What an object takes to make tells what it can do: `(random-generator 42)` needs an
integer, so it can only give the same sequence every time, and one whose numbers cannot be predicted
needs the kernel. Open: what these objects are, how a call finds its function from the types of its
arguments, and how modules are kept from reaching each other through state that they share.

**Namespaces** are left to the middle language: Lisp-0 keeps one namespace. The compiler does
without them, and they would cost the interpreter globals keyed by namespace, functions that
remember theirs, and errors of their own. A file that names no namespace keeps its Lisp-0 meaning,
so adding them later changes no Lisp-0 program. The likely shape is Go's: one namespace per file,
and a name from another namespace always qualified, as `namespace:name`, with the `:` that Lisp-0
reserves. Packages as in Common Lisp are not the model: their reader interns each symbol in the
current package, so reading must alternate with evaluation. Namespaces carry no authority: a name
that any file can write, such as `system:write-file`, is ambient authority under another spelling.
Authority travels as values (see [Authority](#authority)), and namespaces only organise names. Open:
how exports are declared, and whether a macro qualifies the names in its expansion.

**Streams.** The compiler is to read its source from a stream and write its output to one, without
knowing whether it is a file or something else. The basic way to get at a file is to be
`stream-file`, which gives some form of stream on it. Today `read-file` and `write-file` move a
whole file as a bytevector. Open: how streams are supported.

**A compiler without side effects.** Apart from reading its input and writing its output, the
compiler is to work entirely in memory, holding the compiled program as a data structure or a stream
of data. A check can then give a source as literal bytes and get the output as bytes in memory, to
test what a construct compiles to. Today nothing that the compiler makes ever changes, the checker
gives what is wrong in a program as a value, and `compile-program` the executable as a bytevector.
But an error that the reader finds goes to a function that must not return.

**Continuations.** A way to capture the rest of a computation, by continuation-passing style or
otherwise, on which libraries can build asynchronous processing (`await` in JavaScript) and
lightweight threads (as in Go and Java). It bears on the stack of Lisp code, which the compiler
owns, on proper tail calls, on conditions and restarts, and on true parallelism (see
[Generation two](#generation-two--the-larger-features)). A continuation-passing transform makes a
closure for each call that is not in tail position, which only a heap that is collected can afford.

**Destructuring**, as in JavaScript (`const [x, y] = point`), is left to the second compiler (see
[generation one](#generation-one--the-two-languages)). The parameters of a `fn` are a pattern of the
operands of a call, and a pattern is a name, which takes a whole value, or patterns between
brackets, which take a sequence apart, element by element, as in `(fn [[x1 y1] [x2 y2]] ...)`. A
Lisp-0 `fn` is the case of a name, which takes the list of the operands, or of names between
brackets, so it keeps its meaning. A `let` is made of applications of `fn`, so its bindings take the
same patterns.

* A bracketed pattern takes a list and a vector alike, as in Clojure: the brackets are the syntax of
  a sequence of patterns, not the type of what it matches.
* A pattern is strict, as Lisp-0's arity is: a sequence of another length, or a value that is not a
  sequence, is an error, where JavaScript gives `undefined` for a missing element and ignores one
  too many.
* A rest is written `[a b & rest]`, with the `&` that Lisp-0 reserves.
* No name is repeated anywhere in a pattern.
* A mismatch is an error, never a choice between clauses. Clojure's `(fn ([x] ...) ([x y] ...))`,
  which chooses by the number of arguments, has no meaning in Lisp-0, so it can be added.
* The list of the operands is made only when a name takes it whole. Otherwise a call passes its
  operands as it does now, and the parts of an argument are taken without allocating.

Not in the middle language: a macro cannot take the name `fn`, so the bootstrap compiler's own `fn`
would grow, for what the second compiler's source can do without. Open: patterns for maps, and the
error that a nested mismatch gives.

**Persistent collections.** The full language has immutable lists, vectors, maps and sets, and
keywords beside symbols, written as in Clojure. A node of a vector or of a map is an array, which
the middle language adds: like `bytes`, it is made from a list and never changes. No Lisp-0 program
can make one of the new types, so `first`, `+` and the rest can take them without changing what a
Lisp-0 program means.

* A collection needs a type of its own: the middle language is to have a way to define one.
* A macro gets `[a b]` as data, and it must get the same in the middle language as in the full one,
  since the second compiler compiles itself. The middle language therefore has the vectors already.
* Maps and sets need equality and a hash by contents.

**Vectors** are both the collection to index and the numerical workhorse. There is one type, whose
storage the language chooses, and nothing but speed tells one storage from another: equality, hash
and the order of a reduction are those of the elements.

* A vector is made as one contiguous block. Its storage follows its values: if they are all `f32` or
  all `f64`, they are unboxed. One value of another type makes it a block of tagged words, so a
  program that counts on the speed converts with `(f32 v)` or `(f64 v)`.
* Up to 32 elements, an update copies the block, which costs no more than copying a leaf of a trie.
  Points, quaternions and 4×4 matrices are therefore always blocks.
* Above that, an update gives a vector that refers to the same block and adds a trie of the leaves
  that changed, where an empty slot stands for what the block has there. The block is never copied,
  however many vectors are made from one, and each leaf has the storage that suits its own values.
* Arithmetic on whole vectors makes one block of a trie first, and gives a block. A vector that was
  built one element at a time is thus as good as any from its first operation on.
* `bytes` say nothing of what they hold, so reading numbers from them names the format.

**Numbers**, in the spirit of Common Lisp: integers of any size, ratios and floats, in the full
language alone. Arithmetic moves between a fast representation and a slow one by itself, and a
program sees only the value.

* **Integers.** A result that does not fit a fixnum is a bignum, and one that does is always a
  fixnum. Since the tag of a fixnum is zero, the overflow flag of the machine's addition is the
  check. Lisp-0 leaves overflow undefined and rejects the literals that do not fit, so none of its
  programs changes meaning.
* **Ratios.** `/` is exact: `(/ 1 3)` is `1/3`, which is also a literal. `quotient` still truncates.
  A ratio of two fixnums is not kept in lowest terms, so that a long computation does not pay for a
  greatest common divisor at each step. It is reduced when an operation would otherwise make a
  bignum of either term, and when a term is read: by `numerator`, `denominator`, printing or a hash.
  One that comes to an integer is that integer to all that can tell, such as `integer?` or an index.
* **A ratio with a bignum in it is always in lowest terms**: it has no fast representation left to
  stay in, and would only grow. The sum of `1/k` for `k` up to 200 has a denominator of over 1,200
  bits unreduced, and of under 300 reduced.
* **Floats** are `f32` or `f64`. A literal such as `0.1` is an `f32`, and `0.1d0` is an `f64`. An
  operation on two types gives the wider one, in the order integer, ratio, `f32`, `f64`. An `f32`
  fits in a tagged word. So does an `f64` whose exponent takes no more than 8 bits, from about 1e-38
  to 1e38, with all of its precision, and any other is boxed: this is to floats what fixnums and
  bignums are to integers.
* **Exact from inexact.** `rational` gives the exact value of a float, so `(rational 0.1)` is
  `13421773/134217728`, and `rationalize` the simplest ratio that rounds to it, so
  `(rationalize 0.1)` is `1/10`.
* `identical?` compares two numbers by type and value, as `eql` does in Common Lisp, so that it does
  not tell a boxed number from one that is not.
* Neither compiler's own source uses a bignum, a ratio or a float.

Open: floats of any precision. An integer that overflows shows that it needs more room, but nearly
every operation on floats rounds, so nothing shows when an `f64` should grow. They would be asked
for, with a precision that operations then keep. Also open: whether `=` holds between a float and an
exact number of the same value.

**Numerics and linear algebra.** The language is to be fast on the arithmetic of AI, machine
learning and 3D graphics: vectors of floats and small integers, with elementwise operations,
reductions and matrix products on them, and for graphics small vectors, matrices and quaternions. It
is to use the vector instructions of the CPU where there are any.

* **A kernel runs over the memory itself**, which the block of a vector of floats allows. Keeping a
  scalar float untagged in a register, from one operation to the next, is the first job of gradual
  typing and of the optimizer.
* **Vector instructions.** Advanced SIMD (NEON) is part of ARMv8-A, so the baseline needs no
  detection and the reference platform runs it. The extensions (dot product, fp16, bf16, int8 matrix
  multiplication, SVE, SME) are used only when the runtime has found them at start-up, so an
  executable still runs on the generic machine of [Target and host](#target-and-host). Open: how the
  runtime finds them on macOS, where reading an ID register stops the process, as `CTR_EL0` does.
* **The kernels are written in the language**, in the library and over a few vector primitives, as
  the runtime is over the compile-only primitives of Lisp-0: no BLAS and no libc. A matrix product
  is blocked, packs its panels and runs micro-kernels tiled on the registers. Open: whether every
  executable holds the variants for each extension, or a kernel is specialised to the CPU through
  compilation into memory, with the baseline where that is refused.
* **Immutable on the surface, in place underneath.** An operation gives a new vector. The optimizer
  fuses a chain of elementwise operations into one pass and reuses a buffer at its last use, and the
  kernels write to memory that nothing else has yet. Open: how the last use is known.
* **Reproducible results.** Arithmetic is IEEE 754, and no multiplication and addition is fused
  unless the program asks for it. The order of a reduction is not left to the CPU: a sum over four
  lanes and over eight round differently, so a result that depended on the vector length would
  differ between machines. Open: whether the language fixes the order, at some cost on wider
  vectors, or an unordered reduction is an operation of its own.
* **Shapes and small formats.** Open: whether a matrix is a type or a vector with a shape, and how
  the formats that no scalar has (`f16`, `bf16`, small integers) are stored.


Target and host
---------------

The targets are Linux and macOS, both on 64-bit ARM, both from generation zero. Linux is the
reference. macOS is there so that the whole chain, checks included, runs natively on an
Apple-silicon laptop. The two share the front end, the code generator and the prelude. They differ
in the file format and in the system interface, and the runtime is the same for both (see
[macOS](#macos)).

On **Linux** the target is a generic 64-bit ARM machine: plain ARMv8-A, ignoring optional
extensions. Output is a static ELF written directly by the compiler — no object files, no
relocations, no `PT_INTERP`, no libc. Everything the runtime needs comes from raw syscalls. The
arm64 Linux syscall ABI is the same on every machine, so nothing in the output is specific to a
board. The vector extensions that some cores add are the one exception, chosen at run time and never
assumed (see [To design](#to-design)).

**The reference platform is QEMU's `virt` machine** (`qemu-system-aarch64 -M virt`) running a stock
arm64 Linux kernel. It uses a CPU model with no extensions beyond ARMv8.0-A, such as
`-cpu cortex-a57`. Not `-cpu max`, which enables every extension QEMU knows, so code that used one
by accident would still pass. Whatever runs there should run on any arm64 Linux machine: boards,
cloud instances, CI runners. A named CPU model runs only under emulation (TCG), since KVM offers
only `-cpu host`, so the reference catches an accidental extension but is slow: the chain also runs
natively on arm64 hardware.

**The host can be any 64-bit machine.** The interpreter is portable C, so stage 1 can be produced on
any such machine, for either target. Running lc1 and the later stages needs the target's own system:
arm64 Linux, native or emulated, or arm64 macOS. `qemu-aarch64` user-mode emulation runs the static
Linux binaries directly on a non-ARM host and is a cheap way to run the chain, but it is not the
reference: it uses the host's page size and implements the syscalls itself.

### macOS

The macOS target is arm64 Mach-O, for Apple silicon. Intel Macs are not a target. As with the ELF,
the compiler writes the file directly: no object files, no linker. A compiler run names its target
on the command line, since Lisp-0 has no way to ask which system it runs on. Four things differ from
Linux, and only the writer, the start-up and the emitted `syscall` sequence see them:

* **Loading.** A release macOS kernel loads an arm64 executable only through dyld, and dyld stops a
  current program that does not link libSystem. The file therefore names dyld (`LC_LOAD_DYLINKER`)
  and `libSystem.B.dylib` (`LC_LOAD_DYLIB`), and dyld calls its entry point (`LC_MAIN`) like a C
  `main`. It imports nothing from libSystem: its initialisers run before the entry point, and the
  runtime uses nothing else of it.
* **The file.** A Mach-O executable replaces the ELF. A 4 GB `__PAGEZERO` is mandatory and segments
  are aligned to 16 KB. The kernel refuses a mapping that is both writable and executable, so code
  and data are in separate segments, as in the ELF.
* **The signature.** arm64 macOS runs only signed code. An ad-hoc signature needs no certificate:
  one CodeDirectory of SHA-256 hashes over 4 KB pages, at the end of `__LINKEDIT`. To stay free of
  Apple's tools the compiler writes it itself (Go does it in under 300 lines), which puts a SHA-256
  in the prelude. Stage 1 runs it under the interpreter, so its time and memory count against stage
  1, and it is written to allocate little.
* **The system interface.** Apple supports libSystem, not the syscall interface, but the kernel
  accepts a raw syscall from any code. Its convention differs from Linux's: the number in `x16`,
  `svc #0x80` to trap, and an error flagged in the carry bit. `syscall` keeps the meaning that
  Lisp-0 gives it, and the code generator emits the sequence for the target, returning `-errno` as
  on Linux. The numbers differ, so the compiler emits the start-up, the heap and the stack for the
  target, and defines the numbers that the bodies of the duals use as constants of the program. The
  runtime is then one source for every target.

Raw syscalls keep the no-libc rule, the primitives and the structure of the runtime as they are on
Linux. They rely on an interface that Apple does not promise to keep, but the few the runtime needs
(`read`, `write`, `openat`, `close`, `mmap`, `mprotect`, `sigaction`, `exit`) are all older than
arm64 Macs. Since libSystem is in the process anyway, moving the duals onto its functions would only
add imports to the writer.

**Settled by hand-emitting a program**, on macOS 26:

* The image must be position-independent (`MH_PIE`), or the kernel kills it, so dyld slides it. The
  static data holds no address, so there is nothing to rebase (see
  [Code generation notes](#code-generation-notes)).
* The writer emits the segments, `LC_LOAD_DYLINKER`, `LC_LOAD_DYLIB` of libSystem, `LC_UUID`,
  `LC_BUILD_VERSION`, `LC_MAIN`, `LC_CODE_SIGNATURE` and empty symbol tables. The symbol tables are
  not needed there, but older systems were not tried.
* dyld demands libSystem and `LC_UUID` of a program that declares a recent SDK. The writer declares
  SDK 11, which is let off, and includes both all the same.

### Page size

arm64 Linux kernels are built with 4 KB, 16 KB or 64 KB pages, and distributions differ in which
they ship. A layout that only works for 4 KB passes on most machines and fails on the rest, so the
output must work with all three:

* The ELF has two `PT_LOAD` segments: code, readable and executable, from file offset 0, and data,
  readable and writable. Each has `p_vaddr ≡ p_offset (mod 64 KB)` and `p_align = 64 KB`, which
  covers 4, 16 and 64 KB kernels. A `PT_GNU_STACK` asks for a non-executable stack.
* The runtime never hardcodes 4096. Mapping sizes and addresses are rounded to 64 KB, or to the page
  size read from the auxiliary vector (`AT_PAGESZ`).

macOS on Apple silicon uses 16 KB pages, the size that the 4 KB and 64 KB kernels of the reference
platform leave untested: running natively on a Mac covers it. Rounding to 64 KB suits macOS, whose
start-up information has no page size.


The governing principle: two independent axes
---------------------------------------------

* The language the compiler is **written in** is frozen. Call it Lisp-0. It never grows.
* The language the compiler **accepts** grows, up to a fixed limit (see
  [Two compilers](#two-compilers)).

Freezing the first axis keeps the C interpreter able to run the compiler source indefinitely, which
preserves the ability to rebuild the whole toolchain from source forever.
**Every build goes through the interpreter**: no compiled compiler is ever committed or downloaded.

**Frozen means frozen semantics, not just frozen syntax.** The compiled compiler is compiled under
the accepted language's semantics, not under Lisp-0's. The accepted language must therefore be a
strict superset of Lisp-0 that gives every Lisp-0 program exactly the same meaning. Growth may add
constructs and give meaning to programs Lisp-0 leaves undefined. It must never change the meaning of
a defined Lisp-0 program. This is why Lisp-0 leaves fixnum overflow undefined and rejects integer
literals that do not fit a fixnum (see below): a later switch to bignum promotion must not change
the meaning of the compiler's own code.

**Lisp-0 is defined in full before any code is written, and frozen at the fixed point.** Between the
two it can be amended, each change with its reason recorded here. After the freeze, a defect found
in this definition is fixed only by writing down what both implementations already do.

### Two compilers

The compiler written in Lisp-0 is the **bootstrap compiler**. The byte-for-byte invariant applies to
it alone.

It accepts a **middle language**, defined once: Lisp-0 plus macros, local mutation and whatever data
types the second compiler needs. A macro cannot take the name of a special form or of a Lisp-0
global, so the compiler's own source keeps its meaning. Once it accepts the middle language, the
bootstrap compiler stops growing. This bounds the time and memory of stage 1 by design: stage 1 runs
the whole bootstrap compiler under a plain tree-walking interpreter, and the interpreter is not made
faster to keep up.

The **second compiler** is written in the middle language and compiled by the bootstrap compiler. It
implements the full language: the richer syntax, conditions, typing, optimization and parallelism.
It reaches its own fixed point in the ordinary way (it compiles itself twice and the two outputs are
identical).

**Only the second compiler collects garbage.** Neither the interpreter nor the code that the
bootstrap compiler emits ever frees memory: lc1, lc2 and lc3 each run in one heap that is never
collected, like the interpreter. The collector is part of the runtime that the second compiler
emits. Call sc1 the second compiler as the bootstrap compiler builds it, and sc2 the build that sc1
makes of the second compiler's source. sc1 does not collect, so it must compile the second compiler
within one heap; sc2 is the first build that collects. If sc1 does not fit, that first build is
trimmed (its optimizer left off, for instance), for good: every build of sc2 goes through sc1. A
collector in the bootstrap runtime is the last resort, and it would bring back what this rule
removes: a set of compile-only primitives that is enough to write one, constructs guaranteed not to
allocate, an allocation slow path and a root region.


Lisp-0
------

Lisp-0 is a subset of the functional language, not a Scheme that the language later moves away from.
Its rules on data, truthiness and syntax are therefore those of the full language.

It contains only what the compiler cannot reasonably do without, because every form and primitive is
implemented twice: in C in the interpreter, and in the code generator.

**Special forms**, all hardcoded: `quote`, `if`, `fn`, `def`, `let`, `cond`, `and`, `or` (see
`check/lisp0/forms.md`). Their names are reserved, and so are `set!`, which has no meaning in Lisp-0
and is kept for the later languages, `t` and `nil`: they cannot name a global, a parameter or a
`let` binding.

**Data**: pairs, interned symbols, fixnums, strings, bytevectors, functions, `nil` and the kernel
(see [Authority](#authority)).

**Left out**, and why:

* *Macros.* Hardcoding eight special forms in both implementations costs less than a macro expander,
  and the compiled compiler never has to run a transformer at compile time, so compile-time eval
  drops off the critical path.
* *`quasiquote`.* It needs three more reader characters and a recursive special form on both sides.
  The compiler builds lists with `list` and `pair`.
* *Booleans and a separate empty list.* See [Truthiness](#semantic-rules).
* *A character type, and anything outside ASCII.*
* *Floating point.* The compiler computes only on integers, and portable C99 does not fix what
  `double` arithmetic gives (fused multiply-add, excess precision), so the interpreter could not be
  held to the runtime bit for bit. The reader keeps `1.5` an error for the full language to use, and
  a float there is written with a digit before the point, since `.5` is a Lisp-0 symbol (see
  [To design](#to-design)).
* *Assignment and mutation.* There is no `set!`, and no primitive changes a value. Between the bytes
  that it reads and those that it writes, the compiler only computes, and state is an argument. What
  it accumulates goes in a list, from which `bytes` makes a bytevector at once. This costs stage 1
  half as much memory again, well within its budget, and no time.
* *Arrays*, whose use is to be changed in place. The compiler's tables are trees of pairs, and its
  records are short lists.
* *Parameters before a rest list, and `apply`.* A function takes a fixed number of arguments or all
  of them as one list, and the compiler never calls a function with a list of arguments.
* *Structural equality.*
* *Type tests for strings and bytevectors.* The compiler never needs one: what it tells apart are
  forms, which hold only pairs, symbols, integers, strings and `nil`.
* *A loop construct.*

**Names** follow one rule: Clojure's short form where it has a good one (`fn`, `def`, `let`), whole
English words otherwise (`first` and `rest`, not `car` and `cdr`), `?` at the end of a predicate and
`!` at the end of what changes something. The names of the special forms and primitives in this
document are confirmed.

### Semantic rules

The interpreter and the compiled runtime must agree on all of these. Anything not defined here is
undefined, and the compiler source never does it.

**Truthiness.** `nil` is the only falsy value, and it is also the empty list: a list is `nil` or a
pair. It is written `nil` or `()`, and it is not a symbol. There are no booleans. Predicates return
the symbol `t`, whose value is itself and cannot be changed. Every value other than `nil` is true,
including the empty string, the empty bytevector and zero. `if` is therefore a comparison with one
word.

`first` and `rest` of `nil` are `nil`. Of anything else that is not a pair they are an error.

**Immutable data.** No value ever changes, and neither does a variable: a global keeps the value of
its `def`. What is made of parts is made from all of them at once: `bytes` takes a list of bytes and
of bytevectors. The one thing that a program changes is the table of the symbols, which `symbol`
adds to and nothing else can reach.

**Strings.** A string is an immutable sequence of bytes, each in 0–127. Indexing gives a fixnum.
Lisp-0 source is ASCII: the compiler rejects any byte above 127, so the full language is free to
decide what a character is.

**Source text.** Anywhere in a source file, comments and strings included, a byte is printable ASCII
(32–126), a tab, a line feed or a carriage return. Any other byte is an error. That rules out the
other control characters, NUL and DEL, which could otherwise hide in a string or a comment. The
blanks are the space, the tab, the line feed and the carriage return. A comment runs from `;` to the
next line feed, so a carriage return alone does not end it. A string holds any such byte, a raw line
feed or tab included, except `"` and `\`, which are written as escapes. A string with another byte
in 0–127 is built from a bytevector with `bytes->string`.

**Symbol alphabet and reserved syntax.** A Lisp-0 symbol contains only letters, digits and
`- ? ! * + / < > = .`, and does not start like an integer (see Literals). Besides these, the reader
accepts `(`, `)`, `[`, `]`, `'`, `"` and `;`. These and the blanks end a symbol, so `a'b` reads as
the symbol `a`, a quote and the symbol `b`. Every other ASCII punctuation character is rejected
outside strings and comments. That reserves `{ } : # @ ^ ~ & % $ | \ _`, the backquote and the
comma, so the later languages can give them a meaning without changing any Lisp-0 program.

**Brackets** hold the parameters of a `fn` and the bindings of a `let`, as they do in the full
language, so that no language has two ways to write them. Anywhere else, a quoted datum included,
they are a malformed special form, which leaves `[a b]` for the vectors of the later languages. They
are syntax alone: no vector is made, and the operands of a call are passed on the stack. The
interpreter reads them as it does parentheses, and the compiler tells them apart.

**Literals.** An integer is an optional sign, `+` or `-`, and then decimal digits or, after `0x` in
lower case, hexadecimal digits in either case. A word that starts like an integer, with an optional
sign and then a digit, must be one: `1+` and `1.5` are errors, not symbols. A literal that does not
fit a fixnum is an error. In a string, `\n`, `\\` and `\"` are the only escapes.

**Programs.** A program is its top-level forms, evaluated in order, and then the call
`(main kernel arguments)`, where `arguments` is the list of the strings after `--` on the command
line (see `check/lisp0/programs.md`). It ends when `main` returns, with status 0. The top-level
forms have no kernel, so they can only compute.

**Definitions.**

* `def` appears only at top level. There is no internal `def`.
* Evaluating a reference to a global variable that has no definition yet is an error. A function can
  therefore refer to one that is defined later.
* `def` of a name that is already defined, a primitive's included, is an error. The runtime's
  definitions of the [duals](#source-files-and-who-runs-them) are not redefinitions: in compiled
  code a dual has no other definition.
* A `let` of one binding is the application of a `fn`: `(let [name value] body ...)` is
  `((fn [name] body ...) value)`. With more bindings, each is a `let` around the rest, so a binding
  sees those before it, and a name that comes again hides the one before.

This keeps closure conversion a flat copy of captured values, with no assignment conversion and no
letrec. Local recursive helpers are written as top-level definitions. The middle language adds local
mutation, with assignment conversion (boxing variables that are both captured and assigned), which
does not affect the bootstrap.

**Arity.** A function whose parameters are between brackets has a fixed number of them, and calling
it with another number is an error. One whose parameters are a name takes any number of arguments.
Primitives have a fixed number: `+` takes two operands.

**Evaluation order is left to right.** A call evaluates its operator, then its operands, then checks
that the operator is a function and the number of arguments. A primitive checks its operands from
left to right, the type of each before its range. A form that could fail in two ways therefore fails
the same way on both sides.

**Proper tail calls.** Lisp-0 has no loop construct, so every loop is recursion, and proper tail
calls are part of the language.

* Tail positions are: the last expression of the body of a `fn` and of a `cond` clause; both
  branches of `if`; the last operand of `and` and `or`.
* The interpreter's `eval` loops on tail positions instead of recursing.
* The code generator tears down the frame and branches with `b`, not `bl`.

Without this, neither the interpreter nor lc1 could loop over a source file of any size: every
iteration would use a stack frame.

**Identity is the only equality.** `identical?` compares two words: pointer identity for heap
objects, symbols included since they are interned, and value equality for fixnums and `nil`. The
interpreter uses the runtime's tagged words as its values, so both sides do the same comparison.
Comparing strings by content is a Lisp-0 function in the prelude.

**Quoted constants.** A literal can only be a pair, a symbol, a fixnum, a string or `nil`. There is
no bytevector literal.

**Each literal is one object.** Evaluating an occurrence of a literal again gives the same object,
and no other occurrence gives it: equal literals are never merged. Symbols are the exception, since
they are interned. `symbol-name` gives the same string for a symbol every time, and nothing else
gives that string.

**Fixnum arithmetic.**

* Fixnums are 61-bit signed integers, stored as tagged 64-bit words with tag zero (the value times
  8).
* Overflow is undefined, in `+`, `-`, `*`, `shift-left` and `quotient` (of the smallest fixnum by
  −1), and the compiler source never relies on wraparound. Both sides compute on tagged words modulo
  2⁶⁴, so an accidental overflow wraps at 61 bits in the same way on both sides, and lc1 == lc2
  cannot reveal it. The interpreter therefore has a mode in which overflow stops the program, and
  the self-compile runs in it in CI.
* In the interpreter all of this is done on `uint64_t`, with no signed type. C leaves signed
  overflow, left-shifting a negative value and `INT64_MIN / -1` undefined, and right-shifting a
  negative value and converting a word above `INT64_MAX` to `int64_t` implementation-defined. `<`
  compares with the sign bits flipped, division works on magnitudes, and arithmetic right shift is
  implemented explicitly. Nothing relies on compiler flags such as `-fwrapv`.
* Division truncates toward zero, which matches both ARM64 `sdiv` and C99 `/`. Dividing by zero is
  an error: `sdiv` returns 0 without trapping, and in C it is undefined.
* Shift counts must be in 0–63, and any other is `value out of range`. `lslv` and `asrv` use the
  count modulo 64, and in C a shift by 64 or more is undefined.

**Errors.** Both sides check the type of every operand, every index, every argument count, division
by zero and shift counts. Lisp-0 has a fixed table of errors, each with one message and one exit
status. On an error, both sides write exactly that message to stderr and exit with that status: no
values, no locations. A failing program therefore behaves identically on both sides, and the
differential corpus compares failures as well as successes. Errors with more detail belong to the
later languages.

The message is written as the line `error: <message>`. **Program errors** are wrong in the source
itself:

| Status | Message                  | When                                              |
|--------|--------------------------|---------------------------------------------------|
| 10     | `non-ASCII byte`         | a byte above 127, in the source or an argument    |
| 11     | `bad character`          | a disallowed control character or punctuation     |
| 12     | `bad escape`             | an escape other than `\n`, `\\` and `\"`          |
| 13     | `unterminated string`    | the file ends inside a string                     |
| 14     | `bad integer`            | a word that starts like an integer but is not one |
| 15     | `integer out of range`   | a literal that does not fit a fixnum              |
| 16     | `unbalanced form`        | an unclosed list, a stray `)` or `]`, a lone `'`  |
| 17     | `malformed special form` | wrong shape, inner `def`, misplaced brackets      |
| 18     | `reserved name`          | a reserved name used as a variable                |
| 19     | `already defined`        | `def` of a defined name                           |

The compiler rejects all of them before anything runs.
**The interpreter checks only what it cannot read on or take a form apart without**: a string or a
list that the file ends in (13 and 16), a stray `)` or `]` or a lone `'` (16), and a special form
with a part missing, one too many, or something else where a name or a list belongs (17). The rest
need code of their own, and the interpreter leaves them out: a byte, an escape or an integer that
Lisp-0 does not allow (10 to 12, 14 and 15), the rest of 17, and 18 and 19. Under the interpreter a
program that makes one of them is undefined. The bootstrap never runs one, because stage 1 compiles
everything that the interpreter runs, and the compiler rejects it there. The differential corpus
therefore tests these errors against lc1 alone.

**Run-time errors:**

| Status | Message                     | When                                    |
|--------|-----------------------------|-----------------------------------------|
| 30     | `unbound variable`          | reading an undefined global             |
| 31     | `not a function`            | calling anything else                   |
| 32     | `wrong number of arguments` | an arity mismatch                       |
| 33     | `wrong type`                | an operand of the wrong type            |
| 34     | `index out of range`        | an index outside a string or bytevector |
| 35     | `value out of range`        | a number that a primitive cannot accept |
| 36     | `division by zero`          | `quotient` by zero                      |
| 37     | `stack overflow`            | recursion too deep                      |
| 38     | `out of memory`             | the heap is exhausted                   |
| 39     | `cannot read file`          | `read-file` fails                       |
| 40     | `cannot write file`         | `write-file` fails                      |
| 41     | `write failed`              | `write` fails                           |

**Stack overflow and out of memory** are errors of the table, but also resource limits: where they
happen is not defined and differs between the two sides. The differential corpus checks that
unbounded recursion and allocation fail, never where. Each side detects stack overflow in its
cheapest way:

* Compiled code has no check on calls. At start-up it maps a stack of its own for Lisp code, 8 MB
  with an inaccessible guard region of 1 MB below it. The depth then depends neither on `ulimit -s`
  nor on the kernel's stack guard gap. An overflow faults in the guard (SIGSEGV on Linux, SIGBUS on
  macOS), and a handler checks the faulting address and reports the error. The handler runs on `sp`,
  which stays on the stack that the system gave the process, so it needs no alternate stack. It
  never returns: on macOS it is also the trampoline through which the kernel calls a handler.
* The interpreter counts its recursion depth, and its reader counts nesting, since portable C99
  offers neither guard regions nor an alternate stack.

### Authority

Authority travels only along references, as in
[E](https://en.wikipedia.org/wiki/E_(programming_language)) and in Caja, which brought its model to
JavaScript: a function can do what its arguments let it do, and nothing else.

* **The kernel** is the one value that the system and the memory are reached with. `syscall` takes
  it like any function over it: there is no rule on who may call what, only an argument that the
  caller has or has not. Anything else in its place is `wrong type`.
* **A function has a reference** because it was given it as an argument, got it as the result of a
  call, or captured it. No name, primitive or literal gives the kernel: `main` is called with it.
* **The reader grants what a literal makes**, to everybody. Integers, strings, symbols and lists are
  harmless, and no literal is ever to make anything that is not. An address is an integer, which
  anyone can write, so reading memory takes the kernel as well.
* **One object stands for both** the system and the memory, since a system call reads and writes at
  any address that it is given.
* **A function hands out less than the kernel** by handing out a function that captured it.
* **Plain data is passed as data.** The arguments of the command line are a list that `main` gets,
  with no primitive to ask for them.
* **An error is not an effect of the caller's.** `(first 1)` stops the program and the runtime
  reports it, but a program that chooses its message or its status does so with the kernel. The
  reader of the compiler is therefore given the function that reports an error.

These rules bound the functions of a program against each other too. No value changes, so one that
has the kernel can leave it where the others look only by writing over memory with the kernel
itself. That ends with the mutation of the later languages, which have modules to keep apart (see
[To design](#to-design)).

### Primitives

About thirty. Each exists because it cannot be written in Lisp-0, except a few such as `bit-or`,
which would cost too much written in it:

| Group              | Primitives                                       |
|--------------------|--------------------------------------------------|
| Pairs              | `pair`, `first`, `rest`, `pair?`                 |
| Types and identity | `identical?`, `symbol?`, `integer?`              |
| Arithmetic         | `+`, `-`, `*`, `quotient`, `<`                   |
| Bits               | `bit-and`, `bit-or`, `shift-left`, `shift-right` |
| Strings            | `string-length`, `string-byte`, `bytes->string`  |
| Bytevectors        | `bytes`, `bytes-length`, `bytes-get`             |
| Symbols            | `symbol`, `symbol-name`                          |
| System             | `read-file`, `write-file`, `write`, `exit`       |

The last two groups are the **duals** (see below). Everything else that the compiler uses (list
functions, string comparison, tables, SHA-256) is Lisp-0 code in the prelude.

**Parameters.** `b` is a bytevector, `s` a string, `i` an index, `n` a fixnum and `k` the kernel:

* `(bytes parts)` is a new bytevector of the parts in a list, each a byte, in 0–255, or a
  bytevector. `(bytes-get b i)` reads one byte.
* `(bytes->string b)` is the string of the bytes of `b`, where one above 127 is
  `value out of range`. `(string-byte s i)` reads one byte of a string.
* `(symbol s)` is the symbol named `s`. `(symbol "nil")` is no exception, as in Clojure: it is a
  symbol, not `nil`, and no source text reads as it. `symbol` therefore needs no special case on
  either side.
* `(read-file k s)` returns a bytevector. `(write-file k s b)` and `(write k stream b)`, with
  `stream` 1 for stdout or 2 for stderr, take a whole bytevector. `(exit k n)` takes `n` in 0–255.
* `shift-right` keeps the sign.

`write` and `write-file` return `nil`.

**Primitives are values.** The name of a primitive is a global whose value is a function, which can
be passed around and called like any other. It cannot be defined again, so compiled code can always
emit a call by that name inline. The code generator also provides each primitive as a function, for
the other uses.

**Compile-only primitives** are like the others in compiled code, but the interpreter does not have
them, since portable C cannot enter the system: only the runtime and
[compilation into memory](#compilation-into-memory) use them, and the interpreter runs neither.
Their set is frozen with the rest of Lisp-0. An address is a fixnum.

* `(syscall k number a b c d e f)` enters the system and gives what it returns, or minus the error
  number.
* `(load-word k address)` and `(load-byte k address)` read memory.
* `(store-byte! k address n)` writes one byte, `n` in 0–255.
* `(sync-code k address length)` brings the instruction cache up to date with the bytes written to
  that range.
* `(argument-count k)` and `(argument-vector k)` are what the process started with, from which the
  runtime makes the list that `main` gets.
* `(address-of x)` is the address of a heap object, of no use without the kernel.
* `(make-symbol name)` is a new symbol, for the runtime to intern.

Start-up, the heap, the error exits and the stack overflow handler are emitted as code by the
compiler, so the runtime writes no memory and needs no way to reach the stack pointer. `store-byte!`
and `sync-code` were added for compilation into memory, which places code and points a closure at
it, and which the macros of the middle language need. Being compile-only, they cost the interpreter
nothing.


Source files and who runs them
------------------------------

The compiler's source is in three parts.

* **The prelude**: Lisp-0 library code. The interpreter loads it, and the compiler compiles it into
  every image. One source for both sides, so it cannot diverge.
* **The compiler**: reader, closure conversion, code generator, assembler and ELF writer. Loaded by
  the interpreter, compiled into lc1. What is specific to an architecture is in a directory of its
  own, `compiler/arm64/`: the instructions, the code generator, the primitives, the start-up and the
  numbers of the system calls. A single compiler is to generate the code of every architecture, with
  the architecture as an argument like the system, so that any build of it can compile for any
  target. That comes with the second architecture, in a directory beside the first. Each directory
  then gives what the rest of the compiler needs of it as one value, and defines names that no other
  does, since Lisp-0 has no namespaces.
* **The runtime**: Lisp-0 code that uses the compile-only primitives. The interpreter never loads
  it. The compiler reads it as data and compiles it into every image, after the prelude. It holds
  the *duals' bodies*: the Lisp-0 implementation, over syscalls, of each system primitive and of
  `symbol`, which the interpreter implements in C, with the standard library. It defines each like
  any other global, so a program's definition of one is a second definition. What has no counterpart
  in C (start-up, heap setup, the error exits) is not in the runtime: the compiler emits it.

**The duals are the one place where two implementations of the same function are written by hand**,
so there are as few as possible and their contracts are as narrow as possible:

* `read-file` returns a whole file as a bytevector. `write-file` creates a file from a whole
  bytevector. `write` sends a bytevector to stdout or stderr. `exit` ends the program with a status.
  Each takes the kernel first. The list of the command-line arguments is made on both sides too.
* `symbol` returns the unique symbol with a given name, and `symbol-name` its name. The compiler
  emits both inline. For `symbol`, the runtime has a function from a name and a table of symbols to
  the symbol and a table that has it, and changes nothing. The code around it keeps the table, in a
  word of the data that no primitive gives.
* A dual succeeds completely or fails with an error from the table. It never returns an error value,
  so a Lisp-0 program cannot observe a failure.
* Their test is the self-compile: if the two sides differ, lc1 and lc2 differ.

**One known difference.** In compiled code `write-file` creates the file with mode 0755. C99 has no
way to set a mode, so the file the interpreter creates is not executable, and the build marks lc1
executable itself. No Lisp-0 program can observe the difference.


The C interpreter
-----------------

Strict C99, using only `stdio.h`, `stdlib.h`, `string.h` and `stdint.h`. No compiler extensions, no
reliance on compiler flags, no POSIX, so any C99 compiler builds it on any 64-bit host. It is needed
for every build, forever.

**It is only for bootstrapping.** Its one job is to run the compiler's source, to produce lc1. It is
not a way to run or explore Lisp programs: a REPL, a debugger, error recovery and whatever else
serves people writing Lisp belong in compiled code, never here, however little C they would take.

**It is as small as it can be**: about 1,000–1,500 lines. What keeps it small:

* **It only runs files.** `interpreter file... -- argument...` evaluates the top-level forms of each
  file in order, calls `main` and exits. It reads them all first, so that nothing runs if reading
  one fails. There is no REPL.
* **Errors exit.** An error writes its message from the table and exits with its status. There is no
  recovery, so no `setjmp`.
* **The compiler checks the source.** The interpreter leaves out the program errors that need code
  of their own (see [Errors](#semantic-rules)).
* **No collector.** Nothing on the heap is freed. It grows in blocks obtained from `malloc`, so no
  host has to grant it at once, and a reference into it is an offset, never a C pointer (C99 makes
  `uintptr_t` optional). Running out is an error from the table.
* **Frames that cannot be captured are popped.** A function whose body contains no `fn` form can
  never capture its frames. Its call frame and its `let` frames go on a separate frame stack, which
  is reset on return and on a tail call. All other frames are on the heap. Without this, the heap
  would keep a frame for every call of the self-compile. If the self-compile still does not fit, the
  compiler's source changes, not the interpreter.
* **No optimization.** A variable is looked up by walking the environment frames each time. If stage
  1 is too slow, the compiler's source changes.
* **A reader for Lisp-0 only**: parentheses, brackets, `'`, symbols, integers, strings and comments,
  with no check of the bytes, escapes and integers that Lisp-0 allows.
* **Eight special forms and about thirty primitives**, of fixed arity.
* **Nothing that Lisp-0 code can do.** No list library, no string comparison, no hash tables: these
  are in the prelude.
* **Two check modes**, chosen by environment variables: one stops on fixnum overflow (see
  [Fixnum arithmetic](#semantic-rules)), and one reports the heap's high-water mark at exit, so that
  the memory of stage 1 is watched from the first prelude functions on.

**Building with tcc is a requirement, checked in CI.** The interpreter is built with tcc and with
gcc or clang, and the lc1 each build produces must be byte-identical. This turns "any C99 compiler"
into a tested claim, and keeps the bootstrap within reach of a compiler far smaller than gcc.

It is a **semantic specification**, not a throwaway: any divergence from the compiled runtime
becomes a compiler that works under the interpreter and miscompiles itself. Every rule in
[Semantic rules](#semantic-rules) applies to it, except the checks that it leaves to the compiler.

**Same object model as the runtime.** Values are `uint64_t` tagged words with the runtime's tags,
header words and object layouts (see [Object model](#object-model)), allocated from the bump heap.
This removes whole classes of divergence: `identical?` is a word comparison, fixnums wrap at 61 bits
because they are tagged words, and the interpreter doubles as the reference for the heap layout that
the compiled runtime can be checked against. The sharing covers data: pairs, strings and
bytevectors. Functions and the insides of symbols may differ, which no program can observe.

**Structure.**

* Global variables live in a value slot on each symbol.
* Local environments are frames linked to their parent, on the heap or on the frame stack.
* `eval` loops on tail positions (see
  [Proper tail calls](#semantic-rules)).
* The symbol table hashes symbol names by their contents, never by address.

**Stack.** The interpreter runs on the default C stack, typically 8 MB, the same size as compiled
code's. Its depth limit is low enough to be reached before the C stack ends, whichever compiler
built it: it is set from the largest `eval` frame among those compilers, tcc's unoptimised one
included. Deep non-tail recursion in the compiler source also fails under the interpreter at least
as early as under lc1, which is the useful direction.


Bootstrap chain and verification
--------------------------------

```text
interpreter + prelude, compiler  →  lc1
lc1         + compiler source    →  lc2
lc2         + compiler source    →  lc3
```

The interpreter loads the prelude and the compiler, and the compiler then compiles the prelude, the
runtime and itself.

**Strong invariant: lc1 == lc2, byte for byte.** This holds here (unusually) because lc1's bytes are
produced by the compiler's own code generator running under the interpreter, so the same algorithm
produces them both times. It stays available as long as the compiler's source stays in Lisp-0.

**lc2 == lc3 is a determinism check.** If lc1 == lc2, then lc3 comes from the same binary run on the
same input, so a mismatch means the compiled compiler is nondeterministic. The usual cause is
address dependence: even in a non-PIE static binary, the stack and mmap'd regions are randomized
(ASLR). Examples are hashing or ordering by pointer, or reading an uninitialized stack slot. lc3 is
built with another environment and working directory than lc2, which move the initial stack.

**Comparing lc1, lc2 and lc3 does not show which side is at fault.** If lc1 != lc2, the interpreter
and the compiled runtime disagree on some operation the compiler uses: a primitive, a special form
or a dual. lc2 == lc3 only says that the disagreement does not feed back on itself. The fault can be
on either side. For example, a miscompiled `<` used to order something before emission gives a
correct lc1 from the interpreter and identical but wrong lc2 and lc3.

**Localization is by differential testing.** A corpus of small Lisp-0 programs runs under both the
interpreter and lc1, and their output, their stderr and their exit status are compared. The first
diverging program points at the faulty operation. Then the first differing function in the lc1 and
lc2 diff points at where it is used. A mistake that both sides share passes every comparison between
them, so some programs also carry an expected result written by hand.

Emitted binaries must be **deterministic**: no timestamps, paths, addresses, or iteration orders
that differ between the interpreter and the compiled runtime. The interpreter's heap addresses
differ from the runtime's, so the compiler never hashes or orders anything by address, and never
iterates the symbol table to decide emission order. Its own tables hash names by their contents.
Order always comes from source order or an explicit list.

**The chain runs once per target.** Each target has its own lc1, lc2 and lc3, and the invariant
`lc1 == lc2` holds for each. The interpreter produces the same bytes for a target on every host, so
the macOS lc1 that a Linux host builds is the one that the Mac builds.

The full chain, including stage 1 and the differential corpus, runs in CI natively on arm64 Linux,
and on the reference platform with both a 4 KB and a 64 KB page kernel. The interpreter is built by
tcc as well as by gcc or clang, and stage 1 runs in its overflow-checking mode. The macOS chain runs
on an arm64 macOS runner, and its lc1 must be the one that a Linux host builds.


Object model
------------

Committed before any code generation:

* **Tagged values**, shared identically by the interpreter and the runtime. The low 3 bits of a word
  are its tag: 0 for a fixnum, so arithmetic is a bare machine operation, 1 for a pair, 2 for `nil`,
  which is the word 2, and 3 for any other heap object, whose header gives its type. Pairs are most
  of a heap that is never freed, so they have no header: `pair?` is a tag test, and a pair takes 16
  bytes rather than 24.
* **A header word on every other heap object**: the type code in the low 8 bits and the length in
  the 56 above. The length counts the bytes of a string or a bytevector.
* **Layouts.** A pair is `first` and `rest`. A string or a bytevector is its header and its bytes,
  padded with zeros to 8 bytes. The type codes are 1 for a symbol, 2 for a string, 3 for a
  bytevector, 5 for a function and 6 for the kernel, of which there is one. 4 is left for the arrays
  of the middle language.
* **A contiguous bump-allocated heap**: reserve a large region up front as inaccessible
  (`PROT_NONE`), which no system counts against its memory, and make it readable and writable in
  chunks as the heap reaches them. `MAP_NORESERVE` would not do: Linux ignores it under strict
  overcommit, and macOS always. Allocating is a pointer bump and a limit check, and nothing is ever
  freed. Running out is the `out of memory` error.

### 64-bit words are built from pieces

Fixnums hold 61 bits, but the compiler must emit 64-bit values: tagged constants, header words and
ELF fields. For example, fixnum 2⁵⁹ tags to 2⁶², which cannot be computed as `(* n 8)`. The
assembler and ELF writer therefore never form a full 64-bit word as a fixnum. They build words from
16-bit chunks, which map directly onto `movz`/`movk`, or from bytes. For a tagged fixnum `n`, chunk
0 of the tagged word is `(n & 0x1FFF) << 3`, and chunk k ≥ 1 is `(n >> (16k − 3)) & 0xFFFF`, so the
full `n << 3` is never formed. For example, chunk 3 is `(n >> 45) & 0xFFFF`. The same rule holds in
the prelude's SHA-256: a 32-bit rotation masks before it shifts left, since `x << (32 − r)` leaves
the fixnum range.


Code generation notes
---------------------

* **Code is a value.** ARM64 instructions are uniform 4-byte bitfield encodings, so an instruction
  is a fixnum that a function of the assembler gives. Code is a list of instructions, of labels,
  which mark places, of references to labels and of data, put together with `list`: no function of
  the code generator changes anything. The code is laid out in bytes once, at the end, and the
  references are filled in when the addresses are known.
* **Tagged pointers.** A field sits at an odd offset from a tagged pointer (`first` of a pair at
  −1), which the scaled `ldr` and `str` cannot encode, so field access uses `ldur` and `stur`. The
  address of a bytevector is untagged before a syscall gets it.
* **Static data is reached PC-relatively** (`adrp` and `add`), on both targets, so code runs
  wherever the system loads it.
* **Branch range.** `b` and `bl` reach ±128 MB. `b.cond`, `cbz`, `cbnz` and `adr` reach only ±1 MB,
  and `tbz`/`tbnz` only ±32 KB. Conditional branches stay within a single function. A jump to a
  distant target (a shared error handler, the runtime) is an inverted conditional branch over an
  unconditional `b`.
* **Lookup tables** (the places of the globals, the symbols) are trees of pairs that branch on the
  bits of a hash of the name's contents. Adding a key gives a new table, which shares with the old
  one all but the way down to the key.
* **No intermediate representation.** The generator walks the checked forms and gives the code of
  each. A value is left in `x0`.
* **A stack of its own for Lisp code**, addressed by `x28`, with `x29` as the frame pointer. `sp` is
  left to the system, so a push needs no 16-byte alignment.
* **Calls.** The caller pushes the function and the arguments. The callee pops them, which lets a
  tail call replace its frame with one of another size. A function that takes its arguments as a
  list gathers them into one first, so that its frame is that of one parameter.
* **Closures** hold copies of the values they capture. The code of a function is where its closure
  is made, and is branched over.
* **Literals.** A string is a static object. A quoted list or symbol is built by code the first time
  it is evaluated, and kept in a slot of its own, so the static data holds no address and the
  executable runs wherever it is loaded.
* **Inline primitives.** A call of a primitive by its name is emitted inline. Its value as a
  function is, for `+`, `(fn [a b] (+ a b))`, compiled like any other.


Compilation into memory
-----------------------

There is no evaluator besides the C interpreter, which is only for bootstrapping. Code that runs
while a program is compiled, the expander of a macro first of all, is compiled by the same code
generator into the memory of the running compiler, and called there. The `eval` of the second
compiler later works the same way.

**Never under the interpreter.** Only a compiled compiler compiles into memory. The compiler's own
source has no macros, so stage 1 never does: the interpreter loads that part of the compiler with
the rest but never runs it, and needs nothing for it. It is compiled into lc1 like any other code,
and lc1 == lc2 holds as before.

**Compile-time globals.** Code in memory has globals of its own, apart from the compiler's:

* Each is a cell on the heap, which code reaches by its absolute address: nothing on the heap moves.
  A cell holds the word 4 until a `def` fills it, as a slot does.
* They start with the prelude, compiled into memory from `prelude.lisp`, which every compile reads
  anyway, and with the inline primitives as functions.
* The compiler hands in its duals as values. Sharing `symbol`, which is not emitted inline there
  since it would have a table of its own, keeps each symbol one: the `if` that an expander builds is
  the `if` that the checker looks for. Those of the system do nothing without the kernel, which an
  expander is not given: expanding a macro has no effect outside the compiler.

The compiler therefore never needs the addresses of its own globals, which no primitive gives, and a
program can define any name at compile time, `generate` or `map` included, without touching the
compiler's.

**Placing code.**

* At its first use, the compiler reserves a region of 64 MB of addresses, inaccessible, as it does
  for the heap.
* A piece of code goes on pages of its own, after those placed before it, rounded to 64 KB (see
  [Page size](#page-size)). The compiler makes them readable and writable, copies the code in with
  `store-byte!`, makes them readable and executable, and brings the instruction cache up to date
  with `sync-code`. No code that has run is ever rewritten, and nothing placed is freed.
* A piece is a function of no parameters. The compiler makes a closure that captures nothing, points
  its code word, at `address-of` plus 8, at the piece with `store-byte!`, and calls the closure.

**The instruction cache is not left to the kernel**, which promises nothing when a page becomes
executable. `sync-code` cleans the data cache and invalidates the instruction cache over the range:
`dc cvau`, `dsb ish`, `ic ivau`, `dsb ish`, `isb`. It steps 16 bytes at a time, less than the cache
line of any arm64 core in use, since macOS does not let a process read the sizes of the lines from
`CTR_EL0`.

**Settled by a hand-made program on macOS 26**, signed ad hoc like the executables: anonymous memory
written, made readable and executable, and called, then a second piece on a fresh page after it. No
`MAP_JIT` is needed, and so no libSystem: the hardened runtime is what asks for it, and the
executables do not opt into it. Reading `CTR_EL0` stops the process with `SIGILL`, while the cache
instructions themselves are allowed. The same test is still to be run on Linux.

**What the code generator does for it.** Memory is a target of its own, beside `macos` and `linux`:

* A global is the address of its cell, built with `movz` and `movk`.
* A quoted datum or a string is the object that the reader made, by its address, and so is `t`:
  there are no literal slots and no static data.
* The first piece holds copies of the allocation routine and of the error exits, with their
  messages, and later pieces call them with `bl`: the whole region is within its reach. The stack
  overflow handler stays the compiler's, since code in memory runs on the same stack.
* Code in memory shares the heap through its registers: x26 and x27, and x24 for the end of the
  reserved heap, which every executable keeps there from start-up instead of in a data slot. The
  copied allocation routine therefore needs nothing from the compiler's data.
* The code is for the system that the compiler runs on, whatever the target: a constant that the
  compiler was itself compiled with names it.
* The generator gives the code of a piece as a value and changes nothing, so a piece can be compiled
  in the middle of a program.

Errors keep their Lisp-0 meaning: each form is checked against the compile-time globals known so
far, and an error that the checker finds or that running the code meets exits with its status.

**Macros**, in the middle language:

* A macro is a function from a whole form to its expansion, defined in the compile-time globals. The
  middle language has a form that defines a macro and one that defines a helper at compile time.
  Their names are decided with it.
* Expansion is a pass of its own, before the checks. It takes the top-level forms in order and
  expands each in full before the next, so that a macro can be used from the form after its
  definition on. A form whose head names a macro is replaced by what the macro gives, which is
  expanded in turn. A quoted datum is left as it is.
* The name of a macro is reserved in the program, as that of a special form is: no global, parameter
  or binding takes it, so no local name hides a macro.
* The phases are apart. An expander can call the prelude, the duals and what was defined at compile
  time before it, never the program's run-time definitions. A helper needed at both times is defined
  at both.
* Macros are not hygienic. A symbol from `make-symbol` is not interned, so it cannot clash with any
  name in an expansion.
* Building expansions with `pair` alone is heavy: backquote, whose character Lisp-0 reserves, is the
  natural next step for the middle language's reader.

**`eval`**, in the second compiler, uses the same mechanism, with the program's own globals in place
of the compile-time ones: the second compiler owns its runtime and can keep globals in cells from
the start. Its collector must then leave in place what code in memory holds by address, and count
the cells and those objects as roots. The mark-sweep collector planned for
[generation one](#generation-one--the-two-languages) can do both.

**Where it cannot run.** A system that refuses to make executable the memory that was writable, such
as SELinux without `execmem` or a process under `PR_SET_MDWE`, refuses code in memory. There the
compiler expands no macros, so the second compiler cannot be built, though executables run.


Milestones
----------

### Generation zero — reach the fixed point

Nothing else matters until lc1 == lc2.

0. Finish the definition of Lisp-0: confirm each name and write the error table. The interpreter
   cannot start before this.
1. C interpreter running Lisp-0 files. Builds with tcc.
2. Prelude, assembler, and ELF and Mach-O writers in Lisp-0. Validated by hand-emitting a trivial
   print-and-exit program for each: the ELF runs under QEMU's `virt` machine on kernels with 4 KB
   and 64 KB pages, and the Mach-O natively on macOS, which settles the open points of
   [macOS](#macos).
3. Front end: reader and closure conversion. A straight recursive walk. From here on, the heap that
   stage 1 needs is measured against a budget.
4. Code generator and runtime, for each operating system. Produce lc1 for each target.
5. Grind until the invariant holds for each target. Then freeze Lisp-0.

### Generation one — the two languages

1. **The middle language.** The bootstrap compiler learns to compile into memory, then macros on
   that (see [Compilation into memory](#compilation-into-memory)), local mutation, a way to define
   types, and the persistent vectors that a macro gets for brackets. It then stops growing.
2. **The second compiler**, written in the middle language. At first it accepts the middle language
   and optimizes nothing.
3. **Garbage collection**, in the runtime that the second compiler emits: mark-sweep, with
   conservative scanning of the machine stack. sc2 is the first build that collects (see
   [Two compilers](#two-compilers)).
4. **The full language**, in the second compiler: `eval`, compiled into memory as macros are, a REPL
   over it, numbers beyond fixnums, and the richer syntax: keywords, the literals of vectors, maps
   and sets, and other sugar, in the manner of Clojure.
5. **The standard library** with persistent collections and linear algebra, written in the full
   language, and the language reference.

All of it is subject to the frozen-semantics rule.

### Generation two — the larger features

All in the second compiler, in this order:

1. **Conditions and restarts.** First, because the library's error behaviour depends on them. An
   error that no handler takes still writes its Lisp-0 message and exits with its status, so this is
   additive.
2. **Gradual typing.** Before the optimizer, which uses the types.
3. **Optimization.** Performance becomes an objective here, with the fusion of array operations and
   the vectorization of loops.
4. **True parallelism.** Last, because it forces the largest rework of the runtime and the
   collector. Conservative scanning of many stacks with a stop-the-world collector is the expected
   starting point, and the riskiest part of the plan.

### Generation three — reach

* A second backend (RISC-V under user-mode emulation), as the best available correctness audit,
  since it forces the front end and the machine model apart. It joins the first in the same compiler
  (see [Source files and who runs them](#source-files-and-who-runs-them)).
* Separate compilation.
* Tooling: a formatter and a test runner.
* Datoms and a Datomic-style database, as a library.
* Possibly precise GC with compiler-emitted stack maps.


FFI strategy (generation three)
-------------------------------

Syscalls are not FFI and need no machinery. Do those first and see how far they get.

For real C libraries:

* Write an ELF loader in Lisp rather than becoming dynamically linked.
* Generate a specialized calling stub per declared signature using the compiler's own code
  generator, rather than a libffi-style runtime marshaller.
* Restrict the supported subset to scalars and pointers: no structs by value, no variadics.
* Foreign memory is a distinct type from Lisp objects. Copy across the boundary rather than sharing.
* Callbacks need care with root scanning.

Conservative stack scanning handles roots in C frames for free, which is an advantage. It makes a
fully moving collector unavailable, which is an accepted trade. It does not rule out a
mostly-copying collector (Bartlett style), which pins whatever the stack might reference and moves
the rest.


Designs considered and rejected
-------------------------------

* **Emitting C** — self-hosting but not toolchain-independent, and it constrains tail calls.
* **A Go interpreter** — the original plan. Values as an interface with a type switch and
  environments as maps are quick to write. But they give the interpreter a second object model that
  has to be kept in step with the runtime: Go's `==` compares strings by contents, map iteration
  order is randomized, and integers are 64-bit. Rebuilding a modern Go from source also means
  building a long series of older Go releases, starting from Go 1.4.
* **Syscalls in the interpreter** — it would let the interpreter run the runtime's Lisp-0 code, with
  no duals. But a raw syscall cannot be written in portable C99: it needs libc's `syscall` or inline
  assembly, and syscall numbers differ between architectures, so the interpreter would stop running
  on any host.
* **A REPL and error recovery in the interpreter** — convenient, but the interpreter is only for
  bootstrapping, which only ever runs files. A REPL belongs in compiled code.
* **A Mach-O with no dyld and no libSystem** — release macOS kernels load an arm64 executable only
  through dyld, and dyld stops a current program that does not link libSystem. Only development
  kernels make an exception to the first.
* **A compiler for each architecture** — each would stay smaller, and stage 1 with it. But compiling
  for another architecture would take building another compiler first, while another system is only
  an argument.
* **A single RWX segment in the ELF** — the simplest layout, but SELinux without `execmem` and
  `PR_SET_MDWE` refuse a mapping that is both writable and executable, and macOS needs separate
  segments anyway.
* **Unspecified evaluation order** — it leaves open which error a form with two faults reports, and
  lets the compiler source depend on an order that nothing checks: both sides would likely evaluate
  left to right, and lc1 == lc2 would hold regardless.
* **A header on pairs** — one pointer tag and one layout rule, but a pair would take 24 bytes
  instead of 16 in a heap that is never freed.
* **A collector or pre-resolved variables in the interpreter** — they would let the bootstrap
  compiler grow further. Instead the bootstrap compiler stops at the middle language.
* **A rule on who may enter the system**, such as the runtime alone: a second mechanism beside the
  argument that says the same, and one that a check of the source has to enforce.
* **Passing `main` the functions on the system** instead of the kernel: they would have to be made
  for it on both sides, while any program can make them from the kernel.
* **Marking the duals in the source**, with a special form or a rule that a builtin wins over a
  definition of the same name — both need code in the interpreter. Keeping the duals' bodies in the
  runtime, which the interpreter never loads, needs none.
* **Fexprs / quote-only, no special forms** — needs eval plus first-class environments, gives
  dynamic scoping by default, and the compiler must still recognize `if` syntactically to emit a
  branch. Wand's result makes optimization unsound in principle.
* **`let` compiled as the call of a `fn`**, or no `let` at all — it is one in meaning, but as a call
  it would make a closure for every `let` in a heap that is never freed, and a function with a `let`
  would lose the interpreter's frame stack. Recognising `((fn ...) ...)` on both sides costs as much
  as the form.
* **Thunk-based `if` as a plain function** — the compiler needs the special-form handler regardless,
  so it saves nothing where it matters, and it costs a closure per branch.
* **Three distinct values `nil`, `false` and the empty list**, as in Clojure — it keeps "absent"
  apart from "empty" and from "no". A single `nil` is one kind of value fewer on both sides, and
  makes every test one comparison.
* **Falsy empty strings and bytevectors** — it would turn every `if` from a word comparison into a
  type and count check.
* **Moving the compiler to the full language** after the fixed point — it would let the compiler use
  the language's own features, but rebuilding from source would then need a chain of older
  compilers, and lc1 == lc2 would be lost.
* **A bootstrap compiler that accepts the full language** — it would grow with every feature, and
  stage 1 with it.
* **Fully static typing** — Lisp-0 would have to be typeable from the first day, so the type system
  would have to be designed before any code.
* **An evaluator for macros**, written in Lisp-0 and compiled into the compiler, or the C
  interpreter's — a second evaluator whose semantics must be kept in step with the code generator's,
  while the interpreter is only for bootstrapping. Compiling into memory reuses the code generator.
* **Expanders compiled ahead of time into the compiler**, from a file of macros given to its build —
  no code in memory at all, but each set of macros needs a build of the compiler of its own, and a
  program cannot bring its own macros.
* **Having the kernel store for Lisp-0**, by `read`ing the code from a file into place and a code
  address into a closure — it saves a primitive, but writes a file for every piece, and compile-only
  primitives cost the interpreter nothing.
* **The compiler's own globals for code in memory** — it would need the address of each of its
  slots, which no primitive gives, and a definition at compile time could overwrite one of the
  compiler's.
* **Lazy evaluation** — breaks the no-GC bump allocator by allocating a thunk per argument, and
  unsequenced effects are fatal for a code generator that appends bytes in order. Laziness belongs
  in the target language as `delay`/`force`.
