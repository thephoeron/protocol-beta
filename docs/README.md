# PROTOCOL-BETA documentation

PROTOCOL-BETA reads and writes [Protocol Buffers][] in Common Lisp, with no
`protoc`, C++ or CFFI. "Beta" is part of its name, not a stage of release.

[Protocol Buffers]: https://protobuf.dev/

These pages describe the version that they come with. The [build plan][] says what
comes next.

[build plan]: https://github.com/thephoeron/protocol-beta/blob/main/BUILD-PLAN.md

| Page | Covers |
|---|---|
| [Conditions](conditions.md) | Every error the library signals |
| [Numbers and text](values.md) | Floating-point values a Lisp may lack, and strings |
| [Messages](messages.md) | Message classes, their fields, encoding and decoding |
| [Enums](enums.md) | Enums and their values |
| [Well-known types](well-known.md) | Times, durations, JSON values and the rest of Google's own types |
| [JSON](json.md) | Messages as JSON |
| [The text format](text-format.md) | Messages as text for people to read and write |
| [Streams](streams.md) | Messages, as octets, JSON or text, from and to files and connections |
| [Schemas](schemas.md) | Classes from `.proto` files, as a program runs or when it is built, and which files are accepted |
| [Input from strangers](strangers.md) | What decoding guards against, and what is left to you |
| [Choosing a library](choosing.md) | When cl-protobufs is the better choice |
| [Tests](tests.md) | How the library is tested, and what isn't covered |

Every exported symbol has an entry on one of these pages, and a self-test
checks that. Another runs every example and compares its value with the one
shown after `=>`. The examples are read in a package that uses `common-lisp`
and `protocol-beta`:

```lisp
(defpackage #:my-program
  (:use #:common-lisp #:protocol-beta))
```

The package has no nickname. A package-local one is a good choice where your
Lisp has them:

```common-lisp
(defpackage #:my-program
  (:use #:common-lisp)
  (:local-nicknames (#:pb #:protocol-beta)))
```
