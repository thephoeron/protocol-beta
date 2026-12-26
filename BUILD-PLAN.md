# PROTOCOL-BETA build plan

This is the implementation plan for [PITCH.md](PITCH.md), laid out as a
hierarchy three levels deep:

1. **Milestones** (`M1`, `M2`, ...): each becomes a GitHub milestone.
2. **Features** (`F1.1`, `F1.2`, ...): each becomes an issue in its milestone.
3. **Tasks** (the bullets under a feature): each becomes a sub-issue of
   that feature's issue. A feature with only one task stays a single issue,
   with no sub-issue.

Each milestone starts only after Colin approves it, and is built on a draft
pull request opened at its start. The survey of prior art is done; see
[SURVEY.md](SURVEY.md). This plan covers v0.1. "After v0.1" lists what comes
later, and a full code review follows the last of those releases.

Every feature's tests use cl-falsify and follow the same evidence standard as
Colin's other public libraries: every exported symbol tested, branch coverage
measured on SBCL with sb-cover, and each test shown able to fail. Tests read
CR LF and LF the same way.

## Order

| Milestone | Waits for |
|---|---|
| M1, wire layer and portability check | nothing |
| M2, schema compiler | M1, because the design rests on its metaclass check |
| M3, messages | M2 |
| M4, the rest of the binary format | M3 |
| M5, documentation and first release | M4 |

[cl-caveat](https://github.com/thephoeron/cl-caveat) can start on Biscuit's
wire format after M3.

## Settled at the approval

- **The name** is protocol-beta.
- **It is its own library,** not a contribution to an existing one.

## Open decisions

These are Colin's to make, and each can still change. Where the pitch made a
proposal, this plan goes by it, because the pitch was approved as written.
None of them was answered separately.

- **D1, what "native" and "portable" mean** (before M1): this plan reads
  native as pure Common Lisp with no `protoc`, C++ or CFFI, and portable as
  SBCL, CCL, ECL, ABCL, Clasp, CLISP, CMUCL and LispWorks.
- **D2, the package nickname** (before M1): `beta`, after protocol-phi's
  `phi` and protocol-omega's `omega`. It is global and an ordinary word, so
  leaving it out is the alternative.
- **D3, no definer macro** (before M3): schemas come from `.proto` files or a
  plain `defclass`. The alternative is an s-expression form for schemas as
  well.
- **D4, Google's C++ conformance runner in one CI job** (before M4): the
  library itself never touches it. Without it, only the saved requests and
  answers of F4.8 could be replayed, and they would have to be made elsewhere.
- **D5, JSON and the text format in v0.2** (before M5): the first release is
  binary only.

## M1. Wire layer and portability check

### F1.1 System, package and conditions

- Add `protocol-beta.asd`, with Claude as `:author`, Colin as `:maintainer`,
  the MIT licence and a SemVer version read from `VERSION`.
- Name the system and package `protocol-beta`, the test system
  `protocol-beta/test` and the test package `protocol-beta-test`, with the
  nickname D2 decides.
- Define the condition hierarchy. Decoding conditions carry the octet
  position and, once known, the field.

### F1.2 Test harness and continuous integration

- Set up the test system on cl-falsify, a test runner that exits non-zero on
  failure, and the sb-cover branch-coverage script.
- Add a GitHub Actions workflow on Linux for the seven Lisps Colin's other
  libraries use (SBCL, CCL, ECL, ABCL, Clasp, CLISP, CMUCL), with only SBCL
  required to pass and every result visible.
- List each implementation, version and result in the README.

### F1.3 Metaclass check on eight Lisps

- A trial metaclass that takes field facts as slot options in a plain
  `defclass`, reads defaults through `slot-unbound`, and also works for
  classes made at run time.
- Run it on the seven Lisps in CI.
- Write a script that runs the same check on LispWorks, for Colin to run,
  since CI has no LispWorks.
- Record the result for each Lisp. If one can't be made to work, stop and
  bring Colin the choice before M2.

### F1.4 Integers and tags

- Varints up to 64 bits, refusing one that is truncated or too long.
- Signed values: sign extension for negative `int32` and `int64`, and zigzag
  for `sint32` and `sint64`.
- Both fixed widths, little-endian.
- Tags: field number and wire type, refusing field number 0 and unknown wire
  types.

### F1.5 Floating-point bits

- Convert single and double floats to and from their bits, with
  `:infinity`, `:-infinity` and `:nan` where a Lisp can't represent the value.
- Test bit for bit on each Lisp: ordinary values, negative zero, subnormals,
  infinities and NaN.

### F1.6 Text

- Strict UTF-8 encoding and decoding, refusing overlong forms and encoded
  surrogates.
- Surrogate pairs on Lisps whose characters stop at 16 bits, tested with
  characters above U+FFFF.

### F1.7 Bounds and limits

- An octet reader that checks every read against the end of its message.
- Limits on total size and nesting depth, set per call and checked before
  memory is allocated.

## M2. Schema compiler

### F2.1 Tokenizer

- Tokens of the `.proto` language with file, line and column, without using
  the Lisp reader.
- Comments kept, so that they can become documentation strings.

### F2.2 Parser

- proto2, proto3 and Editions files: messages, fields, enums, `oneof`, maps,
  groups, extensions, services, `reserved`, `export` and `local`.
- Options, custom ones included.

### F2.3 Descriptors

- Descriptor objects that mirror Google's `descriptor.proto`.
- No symbol is interned from a schema until classes are made.

### F2.4 Imports and names

- Imports, public imports, a search path, and a clear error for a cycle.
- Name resolution, innermost scope first, as `protoc` does it.

### F2.5 Features

- Resolve features from file to message to field, with proto2 and proto3 as
  two early editions that have their own defaults.
- Refuse an edition newer than this release supports, by name.

### F2.6 Checks and errors

- Refuse invalid schemas: repeated field numbers or names, numbers out of
  range or reserved, unknown types, and proto2 or proto3 constructs in the
  wrong syntax.
- Report each error with file, line and column.
- Limits on the size and nesting of a schema.

### F2.7 Comparison with protoc

- Run a pinned `protoc` once, outside the library, over Google's own test
  schemas, and save its descriptors in a form the tests can read before M3's
  decoder exists. Record the version and the command.
- Compare the compiler's descriptors with them, and list every difference.
- Keep Google's BSD notice with its files.

## M3. Messages

### F3.1 The message metaclass

- `message` and `message-class`, from M1's trial.
- Check field facts when a class is defined.

### F3.2 Classes from a schema

- `load-schema`: make classes from a `.proto` file at run time.
- Rules for turning Protocol Buffers names into Lisp names and packages, with
  an error when two names collide.

### F3.3 Presence and defaults

- An unset field is an unbound slot, and reading it gives the default without
  setting it.
- `field-set-p` and `clear-field`.
- Explicit, implicit and required presence, as the resolved features say.

### F3.4 Enums and oneof

- Enums as keywords, with an unknown number in an open enum kept as an
  integer and in a closed one kept among the unknown fields.
- `oneof`: which member is set, with setting one clearing the others.

### F3.5 Repeated and unknown fields

- Repeated fields as vectors.
- Packed input accepted for any repeated number, whatever the schema says.
  Biscuit's schema needs this already.
- Unknown fields kept in order and written back.

### F3.6 Encoding and decoding

- Encode in field-number order, so that the same message gives the same
  octets on every Lisp, and document that this is not a canonical form.
- Decode under M1's limits, with errors that name the field and position.
- `bytes` fields come back unchanged.

### F3.7 Strict options

- Treat a missing required field, an unknown field or an invalid UTF-8
  string as an error, each set separately.

### F3.8 Biscuit's samples

- All 41 of Biscuit's sample tokens decode and re-encode octet for octet on
  the seven CI Lisps, with the deliberate garbage block in sample 004 refused.
- Check cl-caveat's list of needs against the library as built, and settle
  any gap here first.

## M4. The rest of the binary format

### F4.1 Packed fields

- Write packed or unpacked as the resolved features say.

### F4.2 Maps

- Maps as hash tables, written with keys sorted.
- The last value wins for a repeated key, and a missing key or value takes
  its default.

### F4.3 Groups

- proto2 groups, and Editions' delimited encoding.

### F4.4 Extensions

- Declare, read, set and clear extension fields.
- Keep an extension the program doesn't know as an unknown field.

### F4.5 Merging

- Merge two messages, and merge repeated occurrences of a message field while
  decoding.

### F4.6 Editions 2023 and 2024

- Every feature that changes the binary format, tested on files that mix
  settings.

### F4.7 Google's conformance runner

- A program that answers the runner over standard input and output, and skips
  the JSON and text tests until v0.2.
- One CI job that builds the runner from a pinned release and tests SBCL with
  it, up to Edition 2024.
- Publish the failure list. No required binary test may be on it.

### F4.8 Replay on every Lisp

- Save the runner's requests and expected answers as files.
- Replay them on all seven Lisps in CI, and in the LispWorks script, with no
  C++.

## M5. Documentation and first release

### F5.1 Generated source

- An ASDF component type that turns a `.proto` file into a readable Lisp
  source file of `defpackage`, `defclass` and `deftype` forms.
- Test that generated and loaded classes behave the same.

### F5.2 Documentation

- README with a worked example, a section on decoding input from strangers,
  the results on each Lisp and on the conformance suite, and an "About this
  library" section crediting Claude as author and Colin as orchestrator and
  maintainer.
- API reference for every exported symbol.
- A guide to choosing between this library and cl-protobufs.
- CHANGELOG.

### F5.3 Release readiness

- Confirm full branch coverage, or list each branch not reached with the
  reason.
- Set the release version to 0.1.0 by SemVer. Colin makes the tag.

## After v0.1

Each of these gets its own plan for approval.

- **v0.2:** the well-known types, ProtoJSON and the text format, held to the
  same conformance suite.
- **v0.3:** Edition 2026, decoding from streams, and speed work guided by
  measurements.
