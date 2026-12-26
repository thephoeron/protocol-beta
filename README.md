# PROTOCOL-BETA

A planned native, portable Protocol Buffers library for Common Lisp. It will
read `.proto` files itself, turn them into ordinary CLOS classes, and encode
and decode the binary format the same way on every Lisp, with no `protoc`,
no C++ and no CFFI in the library.

"Beta" is part of the name, not a stage of release.

**Status: being built.** No release yet. The build plan is worked through
milestone by milestone, up to version 0.3.0.

- [PITCH.md](PITCH.md): the approved pitch, with the design, scope,
  portability approach, comparison with the existing libraries, assumptions
  and uncertainties.
- [BUILD-PLAN.md](BUILD-PLAN.md): the implementation plan as milestones,
  features and tasks, with the decisions still open.
- [SURVEY.md](SURVEY.md): the survey (metadata only) of prior art. It found
  eight Common Lisp implementations.

## What it is for

- **Portability:** SBCL, CCL, ECL, ABCL, Clasp, CLISP, CMUCL and LispWorks.
- **Measured correctness:** results on Google's own conformance suite,
  published with their list of failures.
- **Safe decoding by default:** checked bounds, and limits on size and depth.
- **proto2, proto3 and Editions** as one model.

JSON, the text format and the well-known types are planned for v0.2. If you
need Protocol Buffers on SBCL today, the pitch's comparison lists libraries
that already work there.

[cl-caveat](https://github.com/thephoeron/cl-caveat), a planned library of
capability tokens, is to use it for Biscuit's wire format.

## About this library

The pitch, survey and build plan were written by Claude (Anthropic).
"the Phoeron" Colin J.E. Lupton <thephoeron@protonmail.com> asked for the
library, named it and approved the pitch, and orchestrates and maintains the
project.

## License

MIT. See [LICENSE](LICENSE).
