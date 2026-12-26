# Changelog

All notable changes to PROTOCOL-BETA are listed here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses
[Semantic Versioning](https://semver.org/spec/v2.0.0.html). Until 1.0.0 the
API may still change with a minor version. The 0.0.x versions are the
milestones on the way to 0.1.0, the 0.1.x ones those on the way to 0.2.0, and the
0.2.x ones those on the way to 0.3.0.

## [Unreleased]

### Added

- `encode-error-reason`, and `invalid-field-definition-class-name`,
  `invalid-field-definition-slot-name` and `invalid-field-definition-reason`, which read
  what those conditions already held.

### Fixed

- The text of an `invalid-field-definition` no longer calls an enum a message class, or
  an unknown class `NIL`.

## [0.2.2] - 2026-12-26

A milestone on the way to 0.3.0: streams.

### Added

- `read-message` and `write-message`, for a message in a stream of octets, and
  `read-delimited-message` and `write-delimited-message`, for a stream of messages with
  their lengths in front. Memory grows only as octets arrive.
- `read-json` and `write-json`, `read-text` and `write-text`, for JSON and the text
  format in a stream of characters.
- A page on [streams](docs/streams.md).
- A benchmark, in the system `protocol-beta/benchmark`, with
  [figures](benchmark/README.md) for six Lisps.

### Changed

- Messages of classes with many fields are decoded in less time. The benchmark's message
  with a field of every kind takes about half as long as it did on SBCL and Clozure CL,
  and a twentieth on ECL.

## [0.2.1] - 2026-12-26

A milestone on the way to 0.3.0: Edition 2026.

### Added

- Schemas of Edition 2026, with its naming style, visibility and limits on what a
  message or enum declares.
- Names of enum values for JSON alone, from the option `(pb.enumvalue.json)` or the
  argument `json-names` of `ensure-enum`.
- All 6,727 tests of Google's conformance suite for editions up to 2026 pass.

### Changed

- `load-schema` and `schema-source` refuse a file of Edition 2024 whose names break the
  edition's style, or that uses a type which another file keeps to itself, as `protoc`
  does. The file can turn both rules off with
  [features](docs/schemas.md#what-newer-editions-ask-for).

## [0.2.0] - 2026-12-26

Google's well-known types, JSON and the text format. What the two versions below
added is part of it.

### Added

- `encode-text` and `decode-text`, for Google's text format, with expanded `Any`s,
  extensions and groups. All 6,695 tests of Google's conformance suite for editions up
  to 2024 pass: those of the binary format, JSON and the text format.
- The class option `:reserved-names`, for the names that a schema reserves. The text
  format steps over fields with those names.
- A page on [the text format](docs/text-format.md).

### Changed

- JSON is read and written by shasht, and base 64 by cl-base64, two new dependencies,
  instead of code in the library. Errors say where a text stops being JSON. An error
  about a value that its field can't hold says which field, and no longer at which line
  and column: `decode-error-position`, `decode-error-line` and `decode-error-column`
  are `nil` then.
- `decode-json` refuses an exponent of more than 3 digits, not counting zeros at its
  start.

### Fixed

- `decode-json` refuses an `Any` whose message lacks a required field, unless
  `check-required` is false.
- Wrong values in the fields of an `Any`, `Duration` or `FieldMask` make `encode-json`
  signal an `encode-error` and no other error.
- An extension and a field may have the same name in a schema without one hiding the
  other in JSON.

## [0.1.2] - 2026-12-26

A milestone on the way to 0.2.0: JSON.

### Added

- `encode-json` and `decode-json`, for Google's ProtoJSON format. Every JSON test of
  Google's conformance suite that applies passes, the recommended ones too.
- The condition `invalid-text`, and `decode-error-line` and `decode-error-column` for
  errors in a text.

## [0.1.1] - 2026-12-26

A milestone on the way to 0.2.0: Google's well-known types.

### Added

- The classes of Google's well-known types, in the package `google.protobuf`.
- `lisp-value` and `wrap-value`, which turn a timestamp, duration, `Struct`, `Value`,
  `ListValue`, `FieldMask` or wrapper into a Lisp value and back.
- `pack-any`, `unpack-any` and `any-type-name`.
- `message-type-name` and `find-message-type`: a message class knows the full name
  that its schema gives it.
- The names that a schema gives fields and enum values, for JSON and the text format:
  the slot options `:schema-name` and `:json-name`, the class option `:schema-name`,
  and the arguments `schema-name` and `names` of `ensure-enum`.
- The conditions `invalid-value` and `unknown-type`.

### Changed

- `load-schema` and `schema-source` no longer define the well-known types that a
  schema imports, since the library has them.

## [0.1.0] - 2026-12-26

The first release: `.proto` files of proto2, proto3 and Editions 2023 and 2024, and
the whole binary format. What the versions below added is part of it.

### Added

- `schema-source`, which writes what `load-schema` would define as Lisp source, and
  `ensure-schema-package`, which that source calls.
- The system `protocol-beta/asdf`, with a component type for `.proto` files, so a
  program can have its schemas compiled in.
- `unsupported-character`, for a character above U+FFFF on ABCL and CMUCL.
- A page on [input from strangers](docs/strangers.md) and one on
  [choosing a library](docs/choosing.md).

### Changed

- A field's default has to be a value of its type. `:infinity` and the like read as
  this Lisp's own float where it has one.
- `load-schema` takes much less time for enums and messages with very many entries.
- UTF-8 is read and written by babel, a new dependency, instead of code in the
  library. A string that holds a surrogate pair is no longer written as the
  character that the pair stands for, on any Lisp.

### Removed

- Support for Clasp, where babel can't decode text beyond ASCII.
- Characters above U+FFFF on ABCL and CMUCL, which held them as surrogate pairs.

### Fixed

- Decoding a message that comes in very many pieces, each with fields that its class
  doesn't have, took time that grew with the square of its size. A message of 64 MiB
  made for the purpose would have kept a decoder busy for hours.
- A list inside a list in a schema's option is refused. Deep enough ones could
  exhaust the stack.
- `schema-source` no longer runs out of stack on ABCL for an enum with thousands of
  values.
- An import that names a directory is reported as a file that wasn't found, not with
  an error of the Lisp's own.
- A field may be called `protocol-beta:unknown-fields`.
- A NaN in a field without presence no longer signals an arithmetic error on CCL.
- An import whose name looks like a wild pathname no longer signals a file error on
  some Lisps.
- A custom option in a schema may have the name of one of Google's, like `packed` or
  `features`. It was taken for that one, so a valid schema could be refused or make
  `load-schema` signal a `type-error`.

## [0.0.4] - 2026-12-26

### Added

- Extensions: `extension`, `extension-set-p`, `clear-extension` and
  `ensure-extension`. `load-schema` defines those of a schema.
- `merge-message`.
- The MessageSet encoding of proto2, which Google's conformance suite requires.
- Google's conformance suite in CI: all 2,864 binary tests that apply pass, the
  recommended ones included. Its requests are saved, and the test suite replays
  them on every Lisp.

### Fixed

- A tag of more than five octets is refused.

## [0.0.3] - 2026-12-26

### Added

- `load-schema`, which makes classes and enums from a `.proto` file while a
  program runs, with documentation from its comments.
- `encode-message` and `decode-message`, with limits on size and nesting and
  options that make unknown fields, text that isn't UTF-8 and missing required
  fields errors.
- `field-set-p`, `clear-field`, `oneof-case` and `unknown-fields`.
- `ensure-enum`, `enum-values`, `enum-number` and `enum-keyword`.
- Slot options for presence, packing, groups, maps and UTF-8.
- The conditions `unknown-field` and `missing-field`.
- Biscuit's 41 sample tokens as tests: each comes back octet for octet.
- `t/tools/compare-messages-with-protoc.lisp`, which compares the octets of
  random messages with `protoc`'s.

### Changed

- A slot whose options don't describe a valid field is refused when its class is
  defined.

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
