# Pitch: PROTOCOL-BETA — Protocol Buffers in pure, portable Common Lisp, measured by Google's own conformance suite

Date: 2026-12-26 · Status: **approved by Colin 2026-12-26 as protocol-beta (repository thephoeron/protocol-beta; pitched under the working name CL-PROTOWIRE); pitch only, written on request. Not novel: the survey found eight Common Lisp libraries for Protocol Buffers, and four of them already read `.proto` files with no `protoc`. The closest is the set egao1980 built around a fork of cl-protobufs (MIT, proto2 and proto3, first commits August 2026, tested on SBCL only). Next is ag-proto inside atgreen/ag-grpc (MIT, proto3 only, tested on SBCL only). The gap that is left: none of the eight has CI on more than four Lisps, none reports a result on Google's conformance suite for proto3 or Editions, and the most complete one can't be loaded from Quicklisp. The recommendation was to build it as its own library, in stages, with moderate confidence, and the approval goes with that. See "Build, or join one of these?" and [SURVEY.md](SURVEY.md).**
Author: Claude (written on request, not by the scheduled run) · Orchestrator: "the Phoeron" Colin J.E. Lupton <thephoeron@protonmail.com>

## Two things to know first

1. **A pure Lisp route already exists, on SBCL.** If the goal were only "no `protoc`, on SBCL", the honest advice would be to use egao1980's libraries. This pitch stands on portability, measured correctness and safe decoding, and not on being first.
2. **CL-CAVEAT doesn't need a full library.** Biscuit has one fixed proto2 schema and uses eight kinds of field. A throwaway trial of 439 lines, general `.proto` parser included, read and rewrote every Biscuit sample exactly. A full library is worth building for its other users, not because Biscuit requires it.

## How this idea was chosen

Colin chose it. When he approved CL-CAVEAT on 2026-12-26, he judged that it would need full Datalog and Protocol Buffers libraries, and asked for a pitch for a native, portable Protocol Buffers library. He approved this one the same day and named it protocol-beta. So this run generated no candidates, applied no variety rule, ranked nothing and leaves the pool alone.

Against `method/criteria.md`, for the record:

- **Novelty:** low. The criteria say an idea with full prior art isn't pitched at all. This prior art is partial, and he asked for the pitch.
- **Gap filled:** large for anyone off SBCL, medium on SBCL.
- **Usefulness:** high. Two Common Lisp gRPC projects (ag-grpc and clgrpc) each wrote their own Protocol Buffers layer from scratch, gr8s builds on the first, and two Open entries in the pool (Mapbox vector tiles, OpenStreetMap PBF) are built on the format.
- **Fit:** its own library. See "Fold-in verdict".

## Premises checked

| Premise | Whose | Verdict |
| --- | --- | --- |
| CL-CAVEAT needs a full Protocol Buffers library | stated | **Disputed.** Biscuit's `schema.proto` (commit b0f8521) uses varints, length-delimited fields, `oneof`, enums and nesting. It has no floats, fixed-width fields, maps, groups, extensions, services or JSON. |
| Common Lisp has no native, portable one | implied | **Half right.** Native ones exist (egao1980's set, ag-proto, clgrpc, and scymtym's from 2017). None shows it is portable: the CI of the active ones runs SBCL only, or up to four Lisps with `protoc`. |
| "Native" means pure Common Lisp: no `protoc`, no C++, no CFFI | inferred | **Unverified.** Please correct it if you meant something else. |
| "Portable" means SBCL, CCL, ECL, ABCL, Clasp, CLISP, CMUCL and LispWorks | inferred | **Unverified.** Taken from your CI list and your own Lisp. |
| Google's conformance suite is the right measure of correct | inferred | **Verified as usable.** It drives any program over stdin and stdout, and brown/protobuf already does this from Lisp. The runner itself is C++ and doesn't run on Windows. |
| cl-protobufs can be had from Quicklisp | common assumption | **Disputed.** The 2026-11-29 dist has only its helper system, `cl-protobufs.asdf`. `ql-dist:find-system` returns nothing for `cl-protobufs`. |

## The gap

What a Common Lisp programmer can use today:

| Library | Needs `protoc` | Syntax | CI runs on | Google's suite | From Quicklisp |
| --- | --- | --- | --- | --- | --- |
| qitab/cl-protobufs | yes, with a C++ plug-in, even to load the library | proto2, proto3, some Editions | SBCL, CCL, ABCL, ECL | no sign of it in the repository | no |
| egao1980's set (fork of cl-protobufs and three more libraries) | no | proto2, proto3; Editions files parse | SBCL (the fork's own CI also has CCL and ABCL) | no | no, from GitHub's container registry |
| atgreen/ag-grpc's ag-proto | no | proto3 | SBCL | no (it runs ConnectRPC's suite, which tests gRPC) | no |
| brown/protobuf | yes, with a C++ plug-in | proto2 | none in the repository; its README names five Lisps, LispWorks included | yes: proto2 binary, all but a couple of required tests by its README | yes |
| scymtym/cl-protobuf | no | proto2, in part | none seen; needs CFFI | no | no |

The first three are missing from all of them, and the fourth from the most complete one:

1. **A tested claim of portability.** No library here has CI on CLISP, CMUCL, Clasp or LispWorks. brown/protobuf's README says it was tested on CLISP and LispWorks, with nothing in the repository to show how or when.
2. **A measured claim of correctness** for proto3 or Editions.
3. **Editions without `protoc`,** done as Google describes them, with features resolved from file to message to field. cl-protobufs leaves that to `protoc`. Edition 2026 shipped with protobuf 36.0 on 2026-08-20.
4. **Decoding that is safe by default.** cl-protobufs compiles its wire code at `(safety 0)`, and its docstrings warn that array bounds checks are off. It has fixed bounds bugs this year and has a depth limit. That is a fair trade for speed, but tokens and network input from strangers want the opposite default.

## The name

The library is **protocol-beta**, the maintainer's choice. It follows his protocol-phi and protocol-omega, so the parts follow the same pattern, except for a package nickname:

| Part | Name | Where the pattern comes from |
| --- | --- | --- |
| Repository, ASDF system and package | `protocol-beta` | both |
| Test system | `protocol-beta/test`, with its files in `t/` | protocol-phi |
| Test package | `protocol-beta-test` | protocol-phi |
| Package nickname | none for now | protocol-phi has `phi` and protocol-omega has `omega` |
| Name in prose and in the system definition | PROTOCOL-BETA | both |

The maintainer decided on 2026-12-26 to leave the nickname out for now. `beta` was the obvious candidate, but nicknames are global and it is an ordinary word, so another library could claim it. One can be added later without breaking anything that uses the full name. This was D2 in the build plan.

"Beta" also names a stage of release, so the README says in its first lines what the library is, and version numbers alone say how finished it is.

## The idea

A library that reads `.proto` files itself and turns them into ordinary CLOS classes, with an encoder and decoder that behave the same on every Lisp.

### 1. The schema compiler

- A tokenizer and parser for proto2, proto3 and Editions, with imports, `export` and `local`, custom options, `reserved`, extensions and services.
- The result is a tree of descriptors that mirrors Google's `descriptor.proto`. Names resolve innermost scope first, as `protoc` does it.
- **Editions are the core model, not an add-on.** proto2 and proto3 are treated as two early editions with their own defaults, which is what Google's guide for implementers recommends. The rest of the library asks "does this field have presence?" and never "is this proto3?".
- The parser uses no Lisp reader and interns no symbols from a schema until classes are made.

### 2. Messages are plain CLOS classes

No custom definer macro is needed. A metaclass lets a normal `defclass` carry the field facts:

```lisp
(defclass public-key (message)
  ((algorithm :accessor algorithm :initarg :algorithm
              :number 1 :field-type algorithm :label :required
              :documentation "Which signature algorithm the key is for.")
   (key :accessor key :initarg :key
        :number 2 :field-type :bytes :label :required
        :documentation "The key's octets."))
  (:metaclass message-class)
  (:documentation "Biscuit's PublicKey message."))
```

There are two ways to get these classes from a `.proto` file, and both give the same result:

- **While building:** an ASDF component type writes a Lisp source file of `defpackage`, `defclass` and `deftype` forms that you can read and check in.
- **At run time:** a function, `load-schema`, makes the classes through the MOP.

How fields behave:

- **An unset field is an unbound slot.** Reading it gives the default, through the standard `slot-unbound` generic function, and leaves it unset. `field-set-p` and `clear-field` do what they say. So absent and zero are always distinct where the schema makes them distinct.
- **Enums** are keywords, and an unknown number in an open enum stays an integer.
- **A `oneof`** has one slot per member and a function that says which is set. Setting one clears the others.
- **Repeated fields** are vectors, and **maps** are hash tables.
- **Unknown fields** are kept in order and written back.

### 3. The wire format

- Every wire type: varint, both fixed widths, length-delimited, and groups (which Editions kept as "delimited" encoding).
- Packed and unpacked input are both accepted, whichever the schema asks for.
- Output is in field-number order with map keys sorted, so the same message gives the same octets on every Lisp. Google warns that this isn't a canonical form across versions and languages, and the documentation will say so.
- **Safe by default:** every read is bounds-checked. Limits on total size and depth (100, like Google's) apply before memory is allocated. Errors are conditions with the octet position and field.
- Options for strangers' input: treat a missing required field, an unknown field or an invalid UTF-8 string as an error.

### 4. Floats and text, where portability is really hard

This run tried the two libraries people normally use for float bits, on the Lisps at hand:

| Value | SBCL 2.6.11 | ECL 21.2.1 | CLISP 2.49.93+ |
| --- | --- | --- | --- |
| 1.0 | both work | ieee-floats works, float-features errors | same as ECL |
| -0.0 | both work | ieee-floats loses the sign, float-features errors | same as ECL |
| smallest subnormal | both work | ieee-floats works, float-features errors | both error |
| infinity, NaN | float-features works, ieee-floats errors | both error | both error |

ECL and CLISP here are Ubuntu's packages, and your CI's newer builds may do better. It still shows that this needs its own small layer, tested bit for bit on each Lisp. Where a Lisp can't represent infinity or NaN, I propose the values `:infinity`, `:-infinity` and `:nan`, so nothing is lost on a round trip.

Text gets the same care: strict UTF-8, read and written by babel. On Lisps whose characters stop at 16 bits, ABCL among them, characters above U+FFFF are refused.

### 5. JSON and the text format (v0.2)

ProtoJSON and the text format, with the well-known types (`Timestamp`, `Duration`, `Any`, `Struct`, wrappers, `FieldMask`), all in Lisp.

### Out of scope for v0.1

- JSON, the text format and special treatment of the well-known types (v0.2).
- gRPC. Service definitions are parsed and exposed, so a gRPC library can use them.
- Beating cl-protobufs on speed. It has years of SBCL work in it, and this won't match it.
- MessageSet, an old Google-internal encoding.

## What CL-CAVEAT needs, and where each need is met

These are the six needs in the CL-CAVEAT pitch, checked against `schema.proto`:

| Need | Met by | Note |
| --- | --- | --- |
| 1. No outside tools | the design; M2 | No `protoc` and no CFFI, when building or running. |
| 2. proto2 messages | M2, M3 | Presence, required, `oneof`, enums and self-containing messages. |
| 3. The field types it lists | M1, M3 | The list is right. Its `repeated uint32 params` is unpacked by proto2's default, and a decoder has to accept both forms. |
| 4. Exact bytes | M3 | Tried: 41 of 41 sample tokens and 71 of the 72 blocks inside them came back octet for octet. The last block is test 4's deliberate garbage, and it was refused. |
| 5. Strict decoding | M3 | **One correction:** proto2's own default is not to check UTF-8, so rejecting invalid text has to be an option that CL-CAVEAT turns on. In a proto2 schema, unknown enum values land among the unknown fields, so one check covers both. |
| 6. Limits while decoding | M1, M3 | Size and depth, set per call. |

CL-CAVEAT can start on Biscuit after M3, before the first release.

## Build, or join one of these?

Settled at the approval: build this. The comparison stays here to show why.

| Option | For | Against |
| --- | --- | --- |
| **Build this** | The only route to your eight Lisps, one system, MIT, your standards and a measured result | The most work, and another entry in a crowded field |
| **Use egao1980's set** | Works today on SBCL; MIT; very active | Alpha by its own README; SBCL-only CI; five or more packages from a separate registry; still runs on the `(safety 0)` code underneath. By reading, an Editions file is defined with proto3's rules, so fields that should track presence don't |
| **Contribute to qitab/cl-protobufs** | The most complete and best kept; Google staff maintain it | It had a Lisp `.proto` parser and removed it in August 2020, and its 2.0 notes argue against schemas in Lisp. Needs Google's contributor agreement. Being portable and safe by default would mean reworking its core |
| **Extend ag-proto** | MIT, small, readable, active | proto3 only. By reading, it doesn't decode packed repeated numbers, which is proto3's default form, drops unknown fields, and doesn't write a zero in a `oneof` or `optional` field |
| **Revive scymtym's** | Its aim is the nearest to this one | Untouched since 2017 and 2018. cl-protobuf's grammar has no `oneof`, `map`, `extend` or proto3 fields, so it can't read Biscuit's schema, and it needs CFFI. Its successor stopped at the parser and is LLGPL |
| **Only a small codec inside CL-CAVEAT** | Much the smallest job; Biscuit stops waiting | No use to anyone else |

"By reading" means I read the source and didn't run it.

**My recommendation is to build it, with moderate confidence (about 70%).** Portability and a public conformance result are worth having, I found no one else heading there, and both fit how you already run your libraries. What would have changed my mind: if you only care about SBCL and LispWorks, trying egao1980's set on LispWorks first is cheaper. If Biscuit is urgent, the small codec can ship first and be replaced later.

Separately, cl-protobufs has a small, well-defined flaw worth a pull request: it needs `protoc` just to load, because its well-known types are generated on the spot. egao1980's fork fixed that by checking in the generated files.

## Who benefits

- CL-CAVEAT, for Biscuit.
- Anyone on ECL, Clasp, CLISP, CMUCL or LispWorks, who has no tested option now.
- Readers of formats built on Protocol Buffers: vector tiles, OpenStreetMap extracts, ONNX models, OpenTelemetry.
- gRPC libraries in Lisp, two of which carry their own Protocol Buffers code.

## Portability approach

- Dependencies: closer-mop for the metaclass, babel for UTF-8, and from 0.2.0 cl-base64 for base 64 and shasht for JSON. The pitch first proposed closer-mop alone; the maintainer decided on 2026-12-26 that formats like these come from existing libraries.
- **Tried this run on SBCL 2.6.11, ECL 21.2.1 and CLISP 2.49.93+:** the metaclass with field numbers in a plain `defclass`, defaults through `slot-unbound`, and classes made at run time all worked the same. The schema parser and codec trial also gave the same result on all three.
- **Not tried:** CCL, ABCL, Clasp, CMUCL and LispWorks. LispWorks handles custom slot options and the MOP in its own way, so it gets checked first, in M1.
- **Clasp dropped out** when babel became a dependency on 2026-12-26: babel can't decode text beyond ASCII there. The other Lisps above are supported.
- Tests on cl-falsify, with coverage and deliberate-break checks as in your other libraries.
- **How the conformance suite runs:** one CI job builds Google's runner from a pinned release and tests SBCL with it. That is the only place C++ appears. The requests and expected answers are also saved as files, so every Lisp in CI, and LispWorks on your machine, can replay them with no C++.

## Assumptions (please correct any)

- "Native" and "portable" mean what the premises table says.
- Clear and safe comes before fast, and speed work waits until the suite passes.
- MIT for the library. Google's own `.proto` files that ship with it (`descriptor.proto`, the well-known types, the test messages) keep their BSD notice.
- Messages are CLOS instances, not structures. That is slower and works better with your other libraries.

## Implementation plan

The implementation plan is in [BUILD-PLAN.md](BUILD-PLAN.md), as milestones, the features in each and the tasks in each feature. Each milestone waits for the maintainer's approval.

## Questions for you

The approval on 2026-12-26 settled the first two. The other three weren't answered one by one. The plan goes by the proposals below, and each can still change.

1. **Build it, or join one of the others?** (settled) Build it.
2. **Name** (settled): protocol-beta. The check at the approval found no clash; see the survey.
3. (D3 in the build plan) **No definer macro.** The design doesn't need one. Do you want an s-expression way to write schemas as well, beyond plain `defclass`? I'd leave it out.
4. (D5 in the build plan) **JSON and text in v0.2.** Is binary-only right for the first release?
5. (D4 in the build plan) **C++ in one CI job.** Is Google's runner acceptable there, given that the library itself never touches it?

## Prior art

Read this run at the commits listed in the survey: qitab/cl-protobufs, egao1980's cl-protobufs fork, schema-protocol-proto, protobuf-protocol and protobuf-backend-cl-protobufs, atgreen/ag-grpc, brown/protobuf, scymtym/cl-protobuf, scymtym/serialization.protocol-buffer, ndantam/s-protobuf and vydd/clgrpc. The survey has a row for each.

## Fold-in verdict

Its own library. None of cl-falsify, cl-residue, cl-assay, cl-interleave, cl-failpoints, cl-feature-matrix or cl-api-ledger deals with data formats, and none has machinery this would reuse. Folding it into CL-CAVEAT would hide it from everyone else who could use it.

## Uncertainties

- Everything said about the other libraries comes from reading, not running. Their authors may know better, and egao1980's last changed on 2026-12-24.
- The parser trial accepted all 150 `.proto` files that were tried, 145 of them Google's, up to Edition 2026. It was lenient: a few of Google's are invalid on purpose, and nothing was compared with `protoc`'s output.
- protobuf.dev was refused by this workspace's network settings. Its source repository on GitHub was read instead. Its overview page still calls 2024 the latest edition, while its version table gives Edition 2026 as shipping in 36.0 on 2026-08-20. I went with the table.
- GitHub repository search failed (HTTP 502) for the survey and again at the approval, so another library, or a repository already called protocol-beta, isn't ruled out.
- Whether every MOP feature used here works on CCL, ABCL, Clasp, CMUCL and LispWorks is untested. So is the claim that CMUCL's characters stop at 16 bits.
- The size of the work isn't estimated. The trial's 439 lines are not a guide to a finished library.

## Sources consulted

- Biscuit's `schema.proto`, specification and 41 samples (commit b0f8521).
- protocolbuffers/protobuf (commit 034912c): `conformance/README.md`, `conformance.proto`, the runner's options, `descriptor.proto`, and the `.proto` files used in the trial.
- protobuf.dev's source, protocolbuffers.github.io (commit 7ebe57b): Editions overview, features and implementation guide, version support, the note on serialization not being canonical.
- The CL-CAVEAT pitch, `pitch-run.md`, `method/criteria.md`, the pool, and the earlier pitches and surveys (searched for Protocol Buffers, not read in full).
- The libraries above, and the searches in the survey.
