.PHONY: \
	interpreter \
	compiler \
	test \
	clean

.DEFAULT_GOAL := test

# The C compilers that build the interpreter. Each gets a build of its own, build/<compiler>/, and
# every one of them must work: tcc is a requirement, not a convenience, because the bootstrap has to
# stay within reach of a C compiler far smaller than gcc.
COMPILERS ?= gcc tcc

# Strict C99 with no extensions. Beyond optimizing, since the compiler runs under the interpreter,
# the flags only reject what the interpreter must not use: nothing in it relies on them.
CFLAGS ?= -std=c99 -pedantic -Wall -Wextra -Werror -O2

interpreter_sources := $(wildcard interpreter/*.c)
interpreter_headers := $(wildcard interpreter/*.h)
interpreters := $(COMPILERS:%=build/%/interpreter)
# Everything but main, which the checks written in C are linked with.
library_sources := $(filter-out interpreter/main.c,$(interpreter_sources))
lexer_checks := $(COMPILERS:%=build/%/check-lexer)
object_checks := $(COMPILERS:%=build/%/check-object)
reader_checks := $(COMPILERS:%=build/%/check-reader)
eval_checks := $(COMPILERS:%=build/%/check-eval)

interpreter: $(interpreters)

# The compiler, built from source for the system that this runs on, which must be arm64 macOS or
# arm64 Linux. The interpreter loads these sources, in order, to run it. As a program, it is the
# same ones with the runtime after the prelude.
export compiler_files := prelude assembler macho elf reader check code primitives start compiler
system := $(if $(filter Darwin,$(shell uname -s)),macos,linux)
loaded := $(compiler_files:%=compiler/%.lisp)
program := compiler/prelude.lisp compiler/runtime-$(system).lisp compiler/runtime.lisp \
	$(filter-out compiler/prelude.lisp,$(loaded))
builder := build/$(firstword $(COMPILERS))/interpreter

compiler: build/lc

build/lc: $(builder) $(wildcard compiler/*.lisp)
	$(builder) $(loaded) -- $(system) $@ $(program)
	chmod +x $@

build/%/interpreter: $(interpreter_sources) $(interpreter_headers)
	mkdir -p $(dir $@)
	$* $(CFLAGS) -o $@ $(interpreter_sources)

# The checks of the interpreter's parts are C programs of their own.
build/%/check-lexer: check/lexer.c $(library_sources) $(interpreter_headers)
	mkdir -p $(dir $@)
	$* $(CFLAGS) -o $@ check/lexer.c $(library_sources)

build/%/check-object: check/object.c $(library_sources) $(interpreter_headers)
	mkdir -p $(dir $@)
	$* $(CFLAGS) -o $@ check/object.c $(library_sources)

build/%/check-reader: check/reader.c check/print.c check/print.h $(library_sources) \
		$(interpreter_headers)
	mkdir -p $(dir $@)
	$* $(CFLAGS) -o $@ check/reader.c check/print.c $(library_sources)

build/%/check-eval: check/eval.c check/print.c check/print.h $(library_sources) \
		$(interpreter_headers)
	mkdir -p $(dir $@)
	$* $(CFLAGS) -o $@ check/eval.c check/print.c $(library_sources)

test: interpreter $(lexer_checks) $(object_checks) $(reader_checks) $(eval_checks)
	check/interpreter $(interpreters)
	set -e; for check in $(lexer_checks) $(object_checks) $(reader_checks) $(eval_checks); do \
		$$check; \
	done
	check/errors $(COMPILERS:%=build/%)
	check/executables $(interpreters)
	check/compiler $(interpreters)

clean:
	rm -rf build/
