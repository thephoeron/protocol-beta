# Novelty survey: PROTOCOL-BETA

Date: 2026-12-26 · On-demand survey for the pitch [PITCH.md](PITCH.md)
Surveyed under the working name CL-PROTOWIRE; renamed at the approval the same day.
Author: Claude (written on request, not by the scheduled run) · Orchestrator: "the Phoeron" Colin J.E. Lupton

## Summary

This is a **metadata survey**: it searched names, descriptions, exported symbols, the dists' system indexes and code-search hits, then read the source of the closest candidates. A Protocol Buffers codec buried inside a larger program can still have been missed, and several are listed below as unread.

**Verdict: prior art found. Not novel.** Eight Common Lisp implementations were found. Four read `.proto` files in pure Lisp (egao1980's set, ag-proto, clgrpc and scymtym/cl-protobuf), and a fifth stopped at the parser.

**Closest prior art:** egao1980/schema-protocol-proto 0.5.1 with protobuf-protocol 0.5.0, protobuf-backend-cl-protobufs 0.6.0 and a fork of cl-protobufs (all MIT). Together they turn a proto2 or proto3 file into working messages without `protoc`.

**What none of them has:** CI on more than four Lisps, or on CLISP, CMUCL, Clasp or LispWorks; a result on Google's conformance suite for proto3 or Editions; feature resolution for Editions in Lisp; and, for the ones that need no `protoc`, a place in Quicklisp or Ultralisp.

## What was searched

- **Quickdocs** (`https://quickdocs.org/-/search?q=…`): protobuf, protobufs, proto3, protoc, grpc, and also wire-format, varint and proto2, whose result pages were fetched but not read closely. Found: protobuf (brown) and cl-protobufs (qitab). "protoc" also matched unrelated names containing "protocol".
- **Ultralisp** (single words): protobuf, protobufs, protoc, grpc, proto3, varint, descriptorproto. Found: brown/protobuf, ndantam/s-protobuf, qitab/cl-protobufs, qitab/grpc, and an unrelated hit on "grpc" (fukamachi/pira). Nothing for proto3 or descriptorproto.
- **Dist system indexes:** Quicklisp 2026-11-29 and Ultralisp 20261226102000. Quicklisp has `protobuf`, `varint` and `protobuf-conformance` (brown) and only `cl-protobufs.asdf` from qitab: `ql-dist:find-system` returns nothing for `cl-protobufs` itself. Ultralisp has `cl-protobufs`, `protobuf` and `s-protobuf`. Neither has ag-proto, clgrpc, schema-protocol or protobuf-protocol.
- **GitHub code search, Common Lisp:** eleven queries, among them parse-proto-file (6 hits), "protobuf varint wire-type defun" (36), "zigzag varint" (42), "length-delimited protobuf" (33), "protobuf defsystem", proto3 (117) and FileDescriptorProto (2).
- **GitHub repository search:** failed with HTTP 502 on all five queries, as on earlier runs. Forks couldn't be listed either, so a changed fork of one of these libraries isn't ruled out. This lowers confidence.
- **Web:** two searches. They found ag-grpc and scymtym/serialization.protocol-buffer, which the dists don't have.
- **Google's list of third-party implementations** (`docs/third_party.md`): names brown/protobuf and qitab for Common Lisp.

## Libraries read

Each was cloned from GitHub into its own directory and read. **None was loaded or run**, so every statement about behaviour comes from reading.

| Library | Commit, last change | Licence | What it has | What it lacks |
| --- | --- | --- | --- | --- |
| **egao1980** schema-protocol-proto, protobuf-protocol, protobuf-backend-cl-protobufs, cl-protobufs fork | 42a9501, 4a04211, ed1c2f4 (2026-12-24), c0fa20b (2026-12-15); the first three began in August and December 2026 | MIT | A `.proto` lexer and parser with name resolution as `protoc` does it, limits for untrusted schemas and golden tests against `protoc`'s descriptors; `load-schema` evaluates the forms cl-protobufs' plug-in would write; well-known types checked in, so nothing needs `protoc` | Alpha by its README. CI is SBCL on three systems; the fork's own CI has SBCL, CCL and ABCL. Published to GitHub's container registry, not to a dist. Group extensions unsupported. An Editions file keeps no syntax, and the backend then defines it as proto3 with implicit presence; no code reads `features` options |
| **atgreen/ag-grpc**, system ag-proto 1.5.0 | a163e79, 2026-12-05 (began 2026-01-01) | MIT | A proto3 grammar in iparse, CLOS classes, code generation, size and depth limits. Used by atgreen/gr8s for large generated schemas | proto3 only. CI is SBCL on three systems. Repeated fields ignore the wire type, so packed numbers aren't decoded; unknown fields are skipped; default values are never written, even in a `oneof` or an `optional` field; no JSON or text format. Its conformance figures are ConnectRPC's, which test gRPC |
| **qitab/cl-protobufs** | 31a37a1, 2026-12-23 | MIT | The most complete: proto2, proto3, some Edition 2023, JSON, text format, extensions, fast SBCL code, depth limits (added 2026-12-01) | Its compiler is a C++ plug-in for `protoc`, and loading the library compiles the well-known types, so `protoc` is needed for that too. Core code compiled at `(safety 0)`. CI on SBCL, CCL, ABCL and ECL. No mention of the conformance suite in the repository. MessageSet unimplemented |
| **brown/protobuf** | 82201dc, 2023-03-24 | BSD | proto2 with a C++ plug-in; a testee for Google's conformance suite with a published failure list; its README names ABCL, CCL, CLISP, LispWorks and SBCL | proto2 only, no JSON or text, unknown fields dropped, extensions on its to-do list, no CI in the repository |
| **scymtym/cl-protobuf** | 35f7dde, 2017-11-08 | BSD | A pure Lisp compiler with a yacc grammar, class and serializer generation, and tests that use Google's schemas of the time | The grammar leaves out `extend`, services and groups by its own comment, and has no `oneof`, `map`, `reserved` or unlabelled proto3 fields. Needs CFFI for floats. Graph output is SBCL-only |
| **scymtym/serialization.protocol-buffer** | 49b690f, 2018-10-18 | LLGPL | A clean restart: esrap grammars for proto2 and proto3 files and the text format, well tested | Code generation is marked as work in progress; there is no encoder or decoder to use |
| **ndantam/s-protobuf** | c7ee5af, 2015-12-05 | BSD (file headers) | Compiles the binary descriptors that `protoc` writes; an s-expression schema form | Needs `protoc`; its manual lists unknown fields, defaults, extensions and services as missing |
| **vydd/clgrpc** | b998ee8, 2026-01-19 | MIT | A gRPC stack with a proto3 subset, its own small parser and a metaclass for messages | Floats raise an error off SBCL; no `oneof` or `map` found in its parser |

Also looked at: qitab/grpc (uses cl-protobufs), atgreen/gr8s (uses ag-proto).

**Not read, from code-search hits:** nodecode-ai/cells, rahulrajaram/sw4rm, parenworks/CLabber, plops/cl-cl-generator, lisp-mirror/lqml (ships files generated for cl-protobufs), michaeldelago/cl-opentelemetry-proto, hikettei/cl-onnx, maufdez/ProtoGraph and arsenm/cl-protobufs, an older cl-protobufs repository that couldn't be cloned.

**A useful piece of history:** cl-protobufs had its own `.proto` parser in Lisp and removed it on 2020-08-11 (commit c154dc9, 678 lines). Its 2.0 notes say that writing message definitions in Lisp is no longer supported.

## Google's side

Read from protocolbuffers/protobuf (commit 034912c, 2026-12-25) and the source of protobuf.dev (commit 7ebe57b, 2026-12-11).

- **Conformance suite.** A C++ runner starts any program and talks to it over a pipe with length-prefixed `ConformanceRequest` and `ConformanceResponse` messages. It covers binary, JSON and text, sorts tests into required and recommended, takes a list of known failures and stops at proto3 unless `--maximum_edition` says otherwise. It doesn't run on Windows. Google's own implementations keep failure lists too, so a published list is normal.
- **Editions.** `descriptor.proto` defines 2023, 2024 and 2026. The version table gives 36.0, 2026-08-20, for Edition 2026, while the overview page still calls 2024 the latest. Google's guide advises implementers to treat proto2 and proto3 as early editions with inferred features.
- **UTF-8.** `utf8_validation` defaults to NONE for proto2 and VERIFY for proto3.

## Feasibility checks

Throwaway Lisp scripts, kept out of the project, on SBCL 2.6.11 (sbcl.org), ECL 21.2.1 and CLISP 2.49.93+ (both from Ubuntu's packages):

- **Schema and codec.** 439 lines with no dependencies parse `.proto` files and decode and re-encode from the descriptors. On all three Lisps, Biscuit's 33 messages parsed, all 41 sample tokens came back octet for octet, and so did 71 of the 72 blocks inside them. The last is the garbage block of `test004_random_block`, refused with an error, as it should be.
- **Parser reach.** On SBCL, all 150 `.proto` files tried were read without an error: Google's proto2, proto3, Edition 2023, 2024 and 2026 test files, Biscuit's schema and four from ag-grpc. The result wasn't compared with `protoc`'s, and a few of the files are invalid on purpose, so this shows reach and not correctness.
- **Metaclass.** A `defclass` with field numbers and defaults as slot options, defaults read through `slot-unbound`, and a class made with `ensure-class` gave the same result on all three, using closer-mop.
- **Floats.** ieee-floats and float-features, from Quicklisp 2026-11-29, each fail on some of 1.0, -0.0, the smallest subnormal, infinity and NaN on ECL and CLISP. The table is in the pitch.

## Demand

ag-grpc and clgrpc each wrote a Protocol Buffers layer of their own, egao1980 built a way around `protoc`, a Temporal client and LQML's Meshtastic example use cl-protobufs, and OpenTelemetry and ONNX projects turned up in the code search, unread. The project's own pool has two ideas that depend on the format. I didn't look for requests on forums or mailing lists.

## Naming check

**protocol-beta**, checked at the approval on 2026-12-26: no clash found.

- **Dists:** no system or release of that name in Quicklisp 2026-11-29 or Ultralisp 20261226110500. Ultralisp has the maintainer's protocol-phi and protocol-omega.
- **Quickdocs and Ultralisp search:** no project. The string appears on Quickdocs' result page only as the echoed query, and not at all on Ultralisp's.
- **GitHub code search:** 0 hits in Common Lisp, and no `protocol-beta.asd`. Over all languages it gave 341. The first 20 were looked at by repository and path, and none is a library of that name. They include a repository called sub-pools-protocol-beta. Two Swift package files also have the string, and in the one that was opened it is a branch name.
- **Other registries:** no package on PyPI, npm or crates.io.
- **Web:** two searches found no software called protocol-beta.
- **Package nickname `beta`:** GitHub code search found no Common Lisp package with that nickname. Three hits define a package named `beta` inside test code (fade/dsmr-mcp, egao1980/lisp-source-protocol, beberman/Synoptik).
- **Still open:** GitHub repository search failed again (HTTP 502, three tries), so an unindexed or empty repository of that name isn't ruled out. The maintainer's repository list of 2026-12-12 has none.

The names checked for the pitch:

"cl-protowire", "protowire", "cl-protocol-buffers" and "cl-proto" name no system in either dist, and the first and third have no hit in GitHub code search. "cl-proto" is a folder name in lisp-mirror/lqml. Repository search failed, so a repository with one of these names isn't ruled out. Outside Lisp, `protowire` is also the name of a low-level package in Google's Go library (from memory).

## Refused sites and failed searches

- **Refused:** protobuf.dev, by the workspace's network settings. Its source on GitHub was read instead.
- **Failed:** GitHub repository search (HTTP 502, five queries); GitHub's repository and fork listings, which this session's access doesn't cover.
