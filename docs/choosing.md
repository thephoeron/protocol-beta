# Choosing a library

[cl-protobufs][] is the most complete Protocol Buffers library for Common Lisp. It
has been in use for years, Google staff maintain it, and it is written for speed.
PROTOCOL-BETA is new and is written for portability, for having no tools outside
Lisp, and for input that can't be trusted. This page says which fits what. What it
says of cl-protobufs was read in its repository at commit `31a37a1`, of
2026-12-23.

[cl-protobufs]: https://github.com/qitab/cl-protobufs

## Take cl-protobufs if

- **Speed decides.** It compiles code for each message, much of it for SBCL in
  particular. PROTOCOL-BETA goes through a table of a message's fields instead.
- **You use gRPC.** [qitab/grpc][] is built on cl-protobufs. Here services are
  read, and nothing is made of them.
- **`protoc` and a C++ compiler are no trouble.** Its schema compiler is a plug-in
  for `protoc`, written in C++, and loading the library needs it too.

[qitab/grpc]: https://github.com/qitab/grpc

## Take PROTOCOL-BETA if

- **The build should be Lisp alone.** It reads `.proto` files itself, when a
  program is built or while it runs.
- **You use CLISP, CMUCL or LispWorks,** or want the same octets from
  every Lisp. cl-protobufs is tested on SBCL, CCL, ABCL and ECL.
- **Messages come from strangers.** Every read is checked against the bounds of
  the message, in compiled code too, and size and nesting are limited. In
  cl-protobufs some of the code that reads octets is compiled with `(safety 0)`,
  and it limits nesting.
- **You want ordinary classes.** Messages are CLOS instances whose slots are the
  fields, so `defclass` can define them and `describe` can show them.

## Side by side

| | PROTOCOL-BETA | cl-protobufs |
|---|---|---|
| Schemas | read in Lisp | compiled by `protoc` with a C++ plug-in |
| Syntaxes | proto2, proto3, Editions 2023, 2024 and 2026 | proto2, proto3 and Editions; its plug-in declares support up to 2026 |
| Tested on | six Lisps in CI, and LispWorks by hand | SBCL, CCL, ABCL and ECL in CI |
| Google's conformance suite | [every test up to Edition 2026](tests.md#googles-conformance-suite) | no result in its repository |
| JSON | yes | yes |
| Text format | yes | yes |
| Messages | instances of `message-class` | structures |
| Unknown enum values | integers | keywords such as `:%undefined-5` |
| Where to get it | GitHub | GitHub or Ultralisp; Quicklisp has only its ASDF helper |

## How fast it is

On SBCL 2.6.11, on one x86-64 machine, an order with 10,000 lines of four fields,
336,246 octets in all, took 14 ms to encode and 10 ms to decode, or about 24
and 34 million octets a second. Other Lisps are slower, some of them many times: the
[benchmark's page][] has figures for six. The two libraries haven't been measured side
by side.

[benchmark's page]: https://github.com/thephoeron/protocol-beta/blob/main/benchmark/README.md
