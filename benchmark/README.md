# How fast it is

`benchmark.lisp` times decoding and encoding on any Lisp that runs the library. It
uses three loads:

| Load | Octets | What it is |
|---|---|---|
| descriptor | 7,507 | the message that Google's own C++ benchmark reads and writes |
| all types | 924 | one message of [Google's test schemas][] with a field of every kind |
| tokens | 20,356 | the 41 [sample tokens][] of Biscuit, which cl-caveat is to read |

To run it, from the repository's root, in any Lisp with Quicklisp:

```lisp
(push (uiop:getcwd) asdf:*central-registry*)
(ql:quickload "protocol-beta/benchmark")
(protocol-beta-benchmark:run)
```

It prints a table of medians, each of 5 runs of about half a second.

[Google's test schemas]: https://github.com/protocolbuffers/protobuf/blob/v37.1/src/google/protobuf/test_messages_proto3.proto
[sample tokens]: https://github.com/eclipse-biscuit/biscuit/tree/main/samples/current

## This library

Microseconds to decode and to encode each load, at version 0.2.2, on one machine: a
virtual one with 4 cores of an Intel Xeon at 2.1 GHz. Runs differed by up to half.

| Lisp | descriptor | all types | tokens |
|---|---|---|---|
| SBCL 2.6.11 | 203 and 227 | 28 and 35 | 144 and 106 |
| Clozure CL 1.14 | 1,097 and 1,223 | 206 and 134 | 775 and 496 |
| CMUCL 21f | 1,753 and 1,179 | 328 and 190 | 1,625 and 2,096 |
| ECL 21.2.1 | 4,378 and 4,527 | 695 and 783 | 3,075 and 2,178 |
| CLISP 2.49.93+ | 7,056 and 21,785 | 1,503 and 2,341 | 7,666 and 4,238 |
| ABCL 1.10.0 | 401,000 and 269,500 | 17,189 and 12,879 | 17,250 and 10,611 |

ABCL and CMUCL take 40 of the 41 tokens, since one has an emoji, which they have no
character for. On ABCL nearly all the time for the descriptor goes to its text, which
[babel's uncompiled code](../docs/values.md#text) reads and writes.

## Google's C++ library

It hasn't been measured beside this one yet. Google's repository has the benchmark, and
`descriptor.bin` here is the same load: `protoc`'s descriptor of
[`benchmarks/descriptor.proto`][]. To measure it at protobuf 37.1, get the
[source of that release][], and with Bazel and a C++ compiler run its target
`//benchmarks:benchmark`, optimized (`-c opt`). Two of its figures match what is
measured here:

- `BM_Parse_Proto2<FileDesc, NoArena, Copy>` decodes the descriptor to a new message on
  the heap, copying its strings.
- `BM_SerializeDescriptor_Proto2` encodes it, to a buffer that is there already.

Its option `--benchmark_filter` takes a pattern for those names. The other figures use
memory set aside beforehand, or Google's other library, upb.

[`benchmarks/descriptor.proto`]: https://github.com/protocolbuffers/protobuf/blob/v37.1/benchmarks/descriptor.proto
[source of that release]: https://github.com/protocolbuffers/protobuf/tree/v37.1
