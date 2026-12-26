# PROTOCOL-BETA

A native, portable [Protocol Buffers][] library for Common Lisp. It reads
`.proto` files itself, turns them into ordinary CLOS classes, and encodes and
decodes the binary format the same way on every Lisp, with no `protoc`, no C++ and
no CFFI. "Beta" is part of the name, not a stage of release.

[Protocol Buffers]: https://protobuf.dev/

## An example

```lisp
(load-schema "shop.proto"
             :sources '(("shop.proto" "
  edition = '2023';
  package tea_shop;

  // One line of an order.
  message Line {
    string item = 1;
    int32 how_many = 2 [default = 1];
  }

  message Order {
    repeated Line lines = 1;
    oneof payment { string card = 2; bool cash = 3; }
  }
")))

(defparameter *order*
  (make-instance 'tea-shop:order
                 :lines (list (make-instance 'tea-shop:line :item "oolong" :how-many 2)
                              (make-instance 'tea-shop:line :item "a cup"))))

(setf (tea-shop:cash *order*) t)

(encode-message *order*)
=> #(10 10 10 6 111 111 108 111 110 103 16 2 10 7 10 5 97 32 99 117 112 24 1)

(let ((order (decode-message 'tea-shop:order (encode-message *order*))))
  (loop for line across (tea-shop:lines order)
        collect (list (tea-shop:how-many line) (tea-shop:item line))))
=> ((2 "oolong") (1 "a cup"))
```

The schema can be in a file, of course: `(load-schema #p"proto/shop.proto")`. And
it can be [part of an ASDF system](docs/schemas.md#schemas-in-a-system), so that a
program has the classes compiled in. The names above are written as in a package
that uses `protocol-beta`.

## Getting it

It isn't in Quicklisp. Clone it to where ASDF finds it, such as Quicklisp's
`local-projects`:

```sh
git clone https://github.com/thephoeron/protocol-beta.git ~/quicklisp/local-projects/protocol-beta
```

Then `(ql:quickload "protocol-beta")`. It needs four libraries, which are all in
Quicklisp: [babel][] for UTF-8, [shasht][] for JSON, [cl-base64][] for base 64, and
[closer-mop][]. The tests also need
[cl-falsify](https://github.com/thephoeron/cl-falsify).

[babel]: https://github.com/cl-babel/babel
[shasht]: https://github.com/yitzchak/shasht
[cl-base64]: https://quickdocs.org/cl-base64
[closer-mop]: https://github.com/pcostanza/closer-mop

## Documentation

- [docs/](docs/README.md): every function, class and condition, also at
  <https://thephoeron.github.io/protocol-beta/>.
- [Input from strangers](docs/strangers.md): what decoding guards against, and what
  is left to you.
- [Choosing a library](docs/choosing.md): when cl-protobufs is the better choice.
- [CHANGELOG.md](CHANGELOG.md): what each version added.
- [BUILD-PLAN.md](BUILD-PLAN.md), [PITCH.md](PITCH.md) and [SURVEY.md](SURVEY.md):
  the plan, the pitch it came from, and a survey of the eight Common Lisp
  libraries that came before.

## What it is for

- **Portability:** SBCL, CCL, ECL, ABCL, CLISP, CMUCL and LispWorks. See
  [Implementations](#implementations) for what ABCL and CMUCL lack.
- **Measured correctness:** all 6,695 tests of Google's conformance suite that
  apply pass on SBCL, and the other Lisps give the same answers, but for XX that
  ABCL and CMUCL can't. See
  [docs/tests.md](docs/tests.md#googles-conformance-suite).
- **Safe decoding by default:** checked bounds, and limits on size and depth. Any
  octets give a message or a condition that says what is wrong and where.
- **proto2, proto3 and Editions** as one model.
- **[JSON](docs/json.md)** in Google's ProtoJSON form,
  **[the text format](docs/text-format.md)**, and
  **[the well-known types](docs/well-known.md)** as Lisp values.

Edition 2026 comes with version 0.3.0. It isn't the fastest: a table of each
message's fields drives the encoder and decoder, and no code is generated.

[cl-caveat](https://github.com/thephoeron/cl-caveat), a planned library of
capability tokens, is to use it for Biscuit's wire format.

## Implementations

The test suite runs on each of these in GitHub Actions, on Linux:

| Implementation | Version | Result |
|---|---|---|
| SBCL | 2.6.11 (sbcl.org binary release) | passes: 221 tests |
| Clozure CL | 1.14 (binary release) | passes: 221 tests |
| ECL | 21.2.1 (Ubuntu's package; ECL publishes no Linux binaries) | passes: 221 tests |
| ABCL | 1.10.0 (abcl.org binary release, on Java 25) | passes: 221 tests |
| CLISP | 2.49.93+ (Ubuntu's package) | passes: 221 tests |
| CMUCL | 21f (common-lisp.net binary release) | passes: 221 tests |
| LispWorks | 8.1.2 (64-bit, on Windows, run by hand) | 51 of 52 tests of version 0.0.1 passed; the fix for the last one hasn't been run there yet |

Results are for version 0.2.0, except LispWorks, which ran 0.0.1.

- **Clasp** isn't supported, and isn't tested. There, babel can't decode any
  character beyond ASCII: given the octets 195 and 169, `babel:octets-to-string`
  signals an error instead of returning "é". That was with Clasp
  3.0.1-432-g90f0ff882 and babel of 2026-01-01.
- **ABCL and CMUCL** have no characters above U+FFFF, such as emoji. Text with one is
  [refused, or read as octets](docs/values.md#text), and never misread.
- **ABCL** takes long to decode text: 35 seconds for 1 MB, where SBCL took 0.02. It
  takes long to read JSON too.

The test that failed on LispWorks asks for a
float of a number far out of range, where LispWorks returns an infinity instead
of signalling; no message can take that path there. Only SBCL's result decides whether a CI run
passes; each of the others shows its own. GCL is not tested, because Quicklisp
does not support it. CI has no LispWorks; [docs/tests.md](docs/tests.md) says
how to run the suite there.

## About this library

The library, its tests and documentation, and the pitch, survey and build plan
were written by Claude (Anthropic).
"the Phoeron" Colin J.E. Lupton <thephoeron@protonmail.com> asked for the
library, named it and approved the pitch, and orchestrates and maintains the
project.

## License

MIT. See [LICENSE](LICENSE).

The files in `proto/` and `t/data/google/` are Google's, those in
`t/data/descriptors/` were made from them by `protoc`, and the requests in
`t/data/conformance/` come from its conformance suite. They are under Google's
BSD licence, in [proto/LICENSE](proto/LICENSE).

The schema and sample tokens in `t/data/biscuit/` are the Biscuit project's, at
commit `b0f8521`, under the Apache License 2.0 in
[t/data/biscuit/LICENSE](t/data/biscuit/LICENSE).
