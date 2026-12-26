# PROTOCOL-BETA build plan

This is the implementation plan for [PITCH.md](PITCH.md), laid out as a
hierarchy three levels deep:

1. **Milestones** (`M1`, `M2`, ...): each becomes a GitHub milestone.
2. **Features** (`F1.1`, `F1.2`, ...): each becomes an issue in its milestone.
3. **Tasks** (the bullets under a feature): each becomes a sub-issue of
   that feature's issue. A feature with only one task stays a single issue,
   with no sub-issue.

Colin asked on 2026-12-26 for the whole plan to be built: 0.1.0, 0.2.0 and
0.3.0, one milestone after another, with no stop for approval in between. The
work happens on one draft pull request at a time. Each milestone ends with its
tests, documentation, changelog entry and version as its last commit, so that
it can be merged there, and each release ends the same way, ready for Colin to
tag. Each release is reviewed before it is offered, and a full code review
follows the last one (M12). The survey of prior art is done; see
[SURVEY.md](SURVEY.md).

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
| M5, documentation and release 0.1.0 | M4 |
| M6, well-known types | M5 |
| M7, ProtoJSON | M6 |
| M8, the text format and release 0.2.0 | M7 |
| M9, Edition 2026 | M8 |
| M10, streams | M9 |
| M11, speed and release 0.3.0 | M10 |
| M12, full code review | M11 |

[cl-caveat](https://github.com/thephoeron/cl-caveat) can start on Biscuit's
wire format after M3.

## Settled at the approval

- **The name** is protocol-beta.
- **It is its own library,** not a contribution to an existing one.
- **D2, the package nickname** (settled 2026-12-26, after the approval): none
  for now. One can be added later without breaking code that uses the full
  name.

The rest were settled when Colin asked for the plan to be built, as the pitch
and this plan proposed them:

- **D1, what "native" and "portable" mean:** native is pure Common Lisp with
  no `protoc`, C++ or CFFI, and portable is SBCL, CCL, ECL, ABCL, CLISP,
  CMUCL and LispWorks. Clasp was on this list until babel became a
  dependency, since babel can't decode text beyond ASCII there.
- **D3, no definer macro:** schemas come from `.proto` files or a plain
  `defclass`.
- **D4, Google's C++ conformance runner in one CI job:** the library itself
  never touches it.
- **D5, JSON and the text format in 0.2.0:** the first release is binary only.

And one was settled while the plan was being built:

- **C2, libraries for common formats** (settled 2026-12-26): UTF-8 is read and
  written by babel, base 64 by cl-base64 and JSON by shasht, with small checks
  around the calls. The author had put a JSON parser of its own into this plan
  after the approval, and had written UTF-8 and base 64 code as well, without
  asking. Colin decided that existing libraries should do all three. The parser
  of the text format and the printing of floats stay in this library.

## Choices made in this plan

The pitch only named what 0.2.0 and 0.3.0 hold, so the author made these
choices when turning them into milestones. Colin can change any of them until
its milestone starts. None changes the interface of 0.1.0. C2 is settled; see
above.

| Choice | Why | Alternative |
|---|---|---|
| **C1.** The well-known types stay ordinary message classes, with functions that convert them to and from Lisp values (M6). | A decoded `Timestamp` behaves like every other message, and nothing is lost: Lisp's universal time has no nanoseconds. | Decode them straight to Lisp values, which is shorter to use but hides what was on the wire. |
| **C3.** The JSON and text functions return strings and take strings, with stream versions in 0.3.0 (M7, M8, M10). | The conformance suite works on whole payloads, and streams are 0.3.0's subject. | Streams from the start. |
| **C4.** Decoding from a stream reads a length-prefixed message, or a whole stream up to the size limit, into memory first (M10). | One decoder, with one set of checks for strangers' input. Memory stays bounded by the limit. | A second decoder that works on the stream directly, which saves the copy and doubles what has to be trusted. |
| **C5.** Speed work changes no safety setting: no `(safety 0)` anywhere (M11). | Safe decoding is what this library is for. | An opt-in fast mode for trusted input. |

## M1. Wire layer and portability check

### F1.1 System, package and conditions

- Add `protocol-beta.asd`, with Claude as `:author`, Colin as `:maintainer`,
  the MIT licence and a SemVer version read from `VERSION`.
- Name the system and package `protocol-beta`, the test system
  `protocol-beta/test` and the test package `protocol-beta-test`, with no
  package nickname (D2).
- Define the condition hierarchy. Decoding conditions carry the octet
  position and, once known, the field.

### F1.2 Test harness and continuous integration

- Set up the test system on cl-falsify, a test runner that exits non-zero on
  failure, and the sb-cover branch-coverage script.
- Add a GitHub Actions workflow on Linux for the Lisps Colin's other libraries
  use (SBCL, CCL, ECL, ABCL, CLISP, CMUCL, and Clasp until M4), with only SBCL
  required to pass and every result visible.
- List each implementation, version and result in the README.

### F1.3 Metaclass check on eight Lisps

- A trial metaclass that takes field facts as slot options in a plain
  `defclass`, reads defaults through `slot-unbound`, and also works for
  classes made at run time.
- Run it on the Lisps in CI.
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

- Strict UTF-8 by way of babel, refusing overlong forms and surrogates, both
  ways.
- An error for characters above U+FFFF on Lisps whose characters stop at 16
  bits, where babel would return a wrong one.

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
  the CI Lisps, with the deliberate garbage block in sample 004 refused.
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
- Read and write MessageSet, proto2's older encoding of extensions. The pitch left
  it out, but some required binary tests of the conformance suite use it.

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
- Replay them on every Lisp in CI, and in the LispWorks script, with no
  C++.

## M5. Documentation and release 0.1.0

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

- Review the whole of the code against the plan, the style guide and the
  hostile-input requirements, and fix what the review finds.
- Confirm full branch coverage, or list each branch not reached with the
  reason.
- Set the release version to 0.1.0 by SemVer. Colin makes the tag.

## M6. Well-known types

### F6.1 The types

- Ship Google's `.proto` files for the well-known types, with their BSD
  notice, and the classes generated from them, so that nothing has to be
  downloaded or compiled first.
- Resolve an import of `google/protobuf/...` to them without a search path.

### F6.2 Times and durations

- Convert `Timestamp` to and from universal time with nanoseconds, and
  `Duration` to and from seconds with nanoseconds.
- Refuse values outside the ranges Google documents.

### F6.3 Any

- Pack a message into an `Any` and unpack it, by type name.
- Report a type that isn't known, without failing the message around it.

### F6.4 Struct, wrappers and field masks

- Convert `Struct`, `Value` and `ListValue` to and from Lisp values, keeping
  null, false and the empty list apart.
- Convert the wrapper types to and from their values.
- Read and write a `FieldMask`'s paths.

## M7. ProtoJSON

### F7.1 JSON reader and writer

- Read JSON with shasht under limits on size and depth, keeping integers and
  floats exact, and refusing repeated names, trailing commas, comments and
  invalid text.
- Write JSON with shasht, with the shortest digits that read back as the same
  float.
- Read and write base 64 with cl-base64.

### F7.2 Messages as JSON

- Every field type, maps, enums, `oneof`, null, and both spellings of a
  field's name, as Google's ProtoJSON format says.
- Options: ignore unknown fields, write fields with default values, write
  enums as numbers, and keep the schema's field names.

### F7.3 The well-known types as JSON

- The special forms of `Any`, `Timestamp`, `Duration`, `FieldMask`,
  `Struct`, `Value`, `ListValue`, the wrappers and `Empty`.

### F7.4 Conformance

- Answer the runner's JSON tests, in CI and from the saved requests.
- Publish the failure list. No required JSON test may be on it.

## M8. The text format and release 0.2.0

### F8.1 Reading text

- Read Google's text format: nested messages, lists, extensions, the expanded
  form of `Any`, every number and string form, and comments, under the same
  limits.
- Report errors with line and column.

### F8.2 Writing text

- Write a message as text that reads back as an equal message.
- Write unknown fields by number when asked.

### F8.3 Conformance

- Answer the runner's text tests, in CI and from the saved requests.
- Publish the failure list. No required text test may be on it.

### F8.4 Release readiness

- API reference and guides for the new functions, and the results in the
  README.
- Review what 0.2.0 adds, and confirm its branch coverage.
- Set the release version to 0.2.0 by SemVer. Colin makes the tag.

## M9. Edition 2026

### F9.1 Features

- Resolve the features Edition 2026 introduces or changes: the limits on
  schemas, the naming style and the default visibility.

### F9.2 Checks

- Enforce the visibility rules, the naming style and the limits that the
  edition turns on, with the same results as a pinned `protoc` on Google's
  Edition 2026 files.

### F9.3 Conformance

- Raise the runner's highest edition as far as its pinned release goes, and
  publish the result.

## M10. Streams

### F10.1 Binary streams

- Read a message from a binary stream, up to its end or a given length, and
  write one to a stream.
- Read and write streams of length-prefixed messages, telling a clean end from
  one inside a message.

### F10.2 Limits on streams

- Apply the size limit to what the stream declares and to what it delivers,
  growing memory only as octets arrive.

### F10.3 Character streams

- Read and write JSON and the text format from and to character streams.

## M11. Speed and release 0.3.0

### F11.1 Measurements

- A benchmark that runs on every Lisp, on Google's test messages and
  Biscuit's samples, with its numbers recorded before any change.
- A comparison with cl-protobufs on SBCL, reported whichever way it comes out.

### F11.2 Improvements

- Improve what the measurements show to be slowest, keeping every check and
  limit, and record the numbers after each change.

### F11.3 Release readiness

- Review what 0.3.0 adds, and confirm its branch coverage.
- Set the release version to 0.3.0 by SemVer. Colin makes the tag.

## M12. Full code review

### F12.1 The review

- Review the whole library again, file by file, against this plan, the pitch,
  the style guide and the hostile-input requirements.
- Fix what it finds, in a patch release if 0.3.0 is already tagged.
