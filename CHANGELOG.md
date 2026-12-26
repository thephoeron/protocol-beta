# Changelog

All notable changes to PROTOCOL-BETA are listed here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses
[Semantic Versioning](https://semver.org/spec/v2.0.0.html). Until 1.0.0 the
API may still change with a minor version. The 0.0.x versions are the
milestones on the way to 0.1.0.

## [0.0.2] - 2026-12-26

### Added

- The schema compiler, internal for now: it reads proto2, proto3 and Editions
  2023 and 2024 files with their imports, options and features, and checks
  them. Google's own test schemas compile to the descriptors `protoc` 37.1 makes.
- `schema-error`, which gives the file, line, column and reason.
- The `.proto` files that come with `protoc`, as part of the library.
- `t/tools/compare-with-protoc.lisp`, which asks the library and `protoc` about
  the same altered schemas.
- [docs/schemas.md](docs/schemas.md): what is read, how it compares with
  `protoc`, and what isn't checked.

### Fixed

- `float-equals-p` with an infinity on LispWorks.

## [0.0.1] - 2026-12-26

### Added

- The wire layer: variable-length and fixed-width integers, tags, lengths,
  groups, and strict UTF-8, read under limits on size and depth.
- Floating-point numbers bit for bit, with `classify-float` for the values that
  some Lisps lack.
- `message` and `message-class`: ordinary CLOS classes whose slots carry field
  numbers and types, checked on SBCL, CCL, ECL, ABCL, Clasp, CLISP and CMUCL.
- A hierarchy of conditions that say where decoding or encoding went wrong.
- The test suite, with scripts for branch coverage and deliberate breaks, and
  continuous integration on seven Lisps.
- Documentation in `docs/`, whose examples the tests run.
