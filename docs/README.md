# PROTOCOL-BETA documentation

PROTOCOL-BETA reads and writes [Protocol Buffers][] in Common Lisp, with no
`protoc`, C++ or CFFI. "Beta" is part of its name, not a stage of release.

[Protocol Buffers]: https://protobuf.dev/

The library is being built. These pages describe what exists so far; the
[build plan][] says what comes next.

[build plan]: https://github.com/thephoeron/protocol-beta/blob/main/BUILD-PLAN.md

| Page | Covers |
|---|---|
| [Conditions](conditions.md) | Every error the library signals |
| [Numbers and text](values.md) | Floating-point values a Lisp may lack, and strings |
| [Messages](messages.md) | Message classes, their fields, encoding and decoding |
| [Enums](enums.md) | Enums and their values |
| [Schemas](schemas.md) | Classes from `.proto` files, and which files are accepted |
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
