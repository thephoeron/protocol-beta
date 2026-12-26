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
- [docs/](docs/README.md): the documentation of what is built so far, also at
  <https://thephoeron.github.io/protocol-beta/>.
- [CHANGELOG.md](CHANGELOG.md): what each version added.
- [SURVEY.md](SURVEY.md): the survey (metadata only) of prior art. It found
  eight Common Lisp implementations.

## What it is for

- **Portability:** SBCL, CCL, ECL, ABCL, Clasp, CLISP, CMUCL and LispWorks.
- **Measured correctness:** all 2,864 binary tests of Google's conformance suite
  that apply pass on SBCL, and every other Lisp gives the same answers. See
  [docs/tests.md](docs/tests.md#googles-conformance-suite).
- **Safe decoding by default:** checked bounds, and limits on size and depth.
- **proto2, proto3 and Editions** as one model.

JSON, the text format and the well-known types are planned for v0.2. If you
need Protocol Buffers on SBCL today, the pitch's comparison lists libraries
that already work there.

[cl-caveat](https://github.com/thephoeron/cl-caveat), a planned library of
capability tokens, is to use it for Biscuit's wire format.

## Implementations

The test suite runs on each of these in GitHub Actions, on Linux:

| Implementation | Version | Result |
|---|---|---|
| SBCL | 2.6.11 (sbcl.org binary release) | passes: 155 tests |
| Clozure CL | 1.14 (binary release) | passes: 155 tests |
| ECL | 21.2.1 (Ubuntu's package; ECL publishes no Linux binaries) | passes: 155 tests |
| ABCL | 1.10.0 (abcl.org binary release, on Java 25) | passes: 155 tests |
| Clasp | 3.0.1-432-g90f0ff882 (the developers' nightly Ubuntu 24.04 package) | passes: 155 tests |
| CLISP | 2.49.93+ (Ubuntu's package) | passes: 155 tests |
| CMUCL | 21f (common-lisp.net binary release) | passes: 155 tests |
| LispWorks | 8.1.2 (64-bit, on Windows, run by hand) | 51 of 52 tests of version 0.0.1 passed; the fix for the last one hasn't been run there yet |

Results are for version 0.0.4, except LispWorks, which ran 0.0.1. The test that failed on LispWorks asks for a
float of a number far out of range, where LispWorks returns an infinity instead
of signalling; no message can take that path there. Only SBCL's result decides whether a CI run
passes; each of the others shows its own. GCL is not tested, because Quicklisp
does not support it. CI has no LispWorks; [docs/tests.md](docs/tests.md) says
how to run the suite there.

## About this library

The library, its tests and documentation, and the pitch, survey and build plan
were written by Claude (Anthropic).
"the Phoeron" Colin J.E. Lupton <thephoeron@protonmail.com> asked for the
library, named it and approved the pitch, and orchestrates and maintains the
project.

## License

MIT. See [LICENSE](LICENSE).

The files in `proto/` and `t/data/google/` are Google's, those in
`t/data/descriptors/` were made from them by `protoc`, and the requests in
`t/data/conformance/` come from its conformance suite. They are under Google's
BSD licence, in [proto/LICENSE](proto/LICENSE).

The schema and sample tokens in `t/data/biscuit/` are the Biscuit project's, at
commit `b0f8521`, under the Apache License 2.0 in
[t/data/biscuit/LICENSE](t/data/biscuit/LICENSE).
