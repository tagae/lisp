.PHONY: \
	interpreter \
	compiler \
	plugin \
	check-plugin \
	format \
	check-format \
	lint \
	test \
	clean

.DEFAULT_GOAL := test

# Not empty, check/compiler does not name each case as it runs; `make test CHECK_QUIET=` has it do.
export CHECK_QUIET ?= 1

# The C compilers that build the interpreter. Each gets a build of its own, build/<compiler>/, and
# every one of them must work: tcc is a requirement, not a convenience, because the bootstrap has to
# stay within reach of a C compiler far smaller than gcc.
COMPILERS ?= gcc tcc

# A compiler runs under its own name, except tcc: tools/tcc builds it from source, so that it is the
# same tcc everywhere. `make test TCC=tcc` has the tcc of the system build instead.
tcc_prefix := build/tcc-bootstrap
TCC ?= $(tcc_prefix)/bin/tcc
cc_tcc = $(TCC)
cc = $(or $(cc_$*),$*)

# Strict C99 with no extensions. Beyond optimizing, since the compiler runs under the interpreter,
# the flags only reject what the interpreter must not use: nothing in it relies on them.
CFLAGS ?= -std=c99 -pedantic -Wall -Wextra -Werror -O2

interpreter_sources := $(wildcard interpreter/*.c)
interpreter_headers := $(wildcard interpreter/*.h)
interpreters := $(COMPILERS:%=build/%/interpreter)
# Everything but main, which the checks written in C are linked with.
library_sources := $(filter-out interpreter/main.c,$(interpreter_sources))
object_checks := $(COMPILERS:%=build/%/check-object)
reader_checks := $(COMPILERS:%=build/%/check-reader)
eval_checks := $(COMPILERS:%=build/%/check-eval)

# The sources have a layout: that of .clang-format for the C ones, 4 spaces of indentation for the
# shell scripts, and that of .rumdl.toml for the documents. `make format` applies it, and
# `make check-format`, which `make test` runs first, fails on a file that does not have it.
# `make lint` has shellcheck go over the scripts. macOS keeps clang-format among its developer
# tools instead of on the path.
CLANG_FORMAT ?= $(or $(shell xcrun --find clang-format 2>/dev/null),clang-format)
formatted := $(interpreter_sources) $(interpreter_headers) $(wildcard check/*.c check/*.h)
# The scripts that shfmt finds by their shebang, and those that are only sourced, which have none.
shell_scripts = $(shell shfmt -f check compiler docs tools) check/messages tools/intellij/ide

interpreter: $(interpreters)

# What the tcc builds wait for it, when it is the one built from source.
tcc_builds := $(filter build/tcc/%,$(interpreters) $(object_checks) $(reader_checks) \
	$(eval_checks))

ifeq ($(TCC),$(tcc_prefix)/bin/tcc)
$(tcc_builds): $(TCC)

$(TCC): tools/tcc
	tools/tcc $(tcc_prefix)
endif

# The compiler, built from source for the system that this runs on, which must be arm64 macOS or
# arm64 Linux. The interpreter loads and runs its sources, which compiler/files lists in order.
system := $(if $(filter Darwin,$(shell uname -s)),macos,linux)
builder := build/$(firstword $(COMPILERS))/interpreter

compiler: build/lc

build/lc: $(builder) $(wildcard compiler/*.lisp) compiler/files compiler/build
	compiler/build -i $(builder) $(system) $@
	chmod +x $@

build/%/interpreter: $(interpreter_sources) $(interpreter_headers)
	mkdir -p $(dir $@)
	$(cc) $(CFLAGS) -o $@ $(interpreter_sources)

# The checks of the interpreter's parts are C programs of their own.
build/%/check-object: check/object.c $(library_sources) $(interpreter_headers)
	mkdir -p $(dir $@)
	$(cc) $(CFLAGS) -o $@ check/object.c $(library_sources)

build/%/check-reader: check/reader.c check/print.c check/print.h $(library_sources) \
		$(interpreter_headers)
	mkdir -p $(dir $@)
	$(cc) $(CFLAGS) -o $@ check/reader.c check/print.c $(library_sources)

build/%/check-eval: check/eval.c check/print.c check/print.h $(library_sources) \
		$(interpreter_headers)
	mkdir -p $(dir $@)
	$(cc) $(CFLAGS) -o $@ check/eval.c check/print.c $(library_sources)

# The IntelliJ plugin is built against an IDE that is installed (see tools/intellij/ide), which
# `make test` does not need, so it leaves the plugin and its check out.
plugin:
	tools/intellij/build

check-plugin:
	check/intellij

format:
	$(CLANG_FORMAT) -i $(formatted)
	shfmt -i 4 -w $(shell_scripts)
	rumdl fmt

check-format:
	$(CLANG_FORMAT) --dry-run -Werror $(formatted)
	shfmt -i 4 -d $(shell_scripts)
	rumdl check

lint:
	shellcheck -x $(shell_scripts)

test: check-format lint interpreter $(object_checks) $(reader_checks) $(eval_checks)
	check/interpreter $(interpreters)
	set -e; for check in $(object_checks) $(reader_checks) $(eval_checks); do \
		$$check; \
	done
	check/errors $(COMPILERS:%=build/%)
	check/executables $(interpreters)
	check/compiler $(interpreters)

clean:
	rm -rf build/
