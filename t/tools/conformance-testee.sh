#!/bin/sh
# What Google's conformance runner starts: conformance-testee.lisp on SBCL.
exec "${SBCL:-sbcl}" --noinform --disable-debugger --no-userinit \
  --load "$(dirname "$0")/conformance-testee.lisp" --quit
