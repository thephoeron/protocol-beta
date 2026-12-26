# Tests

The suite is written with [cl-falsify][]. Each test states a claim that a
result could contradict. Tests of general claims draw 300 random cases, enough
to put the rate of failure below 1 in 100 with 95% confidence.

[cl-falsify]: https://github.com/thephoeron/cl-falsify

```common-lisp
(asdf:test-system "protocol-beta")
```

It runs on six Lisps in GitHub Actions. These scripts do the rest, each run
from the repository's root:

- `t/tools/run-tests.lisp` runs the suite in any Lisp, as a script. On
  LispWorks for Windows: `lw81.exe -build t/tools/run-tests.lisp`.
- `t/tools/coverage.lisp` measures branch coverage on SBCL, and lists each
  line that isn't covered.
- `t/tools/compare-with-protoc.lisp` compares the library's verdict on altered
  schemas with `protoc`'s. It needs a `protoc` 37.1 program.
- `t/tools/compare-messages-with-protoc.lisp` compares the octets and the text of random
  messages with what `protoc` writes for them. It needs `protoc` too.
- `t/tools/protoc-descriptors.lisp` writes `protoc`'s descriptors of Google's
  schemas, which the tests compare with, to `t/data/descriptors/`. It needs
  `protoc` too.
- `t/tools/deliberate-breaks.lisp` breaks the library in the ways that
  `t/tools/breaks.sexp` lists, one at a time, and checks that the tests notice.

## Google's conformance suite

Google tests its own Protocol Buffers libraries with a runner, a C++ program that
sends requests to a program and judges the answers. A CI job builds the runner
from protobuf 37.1 and points it at the library on SBCL, for editions up to 2026,
with the recommended tests enforced as well as the required ones:

| Tests | Passed | Skipped | Failed |
|---|---|---|---|
| Binary input and output | 2865 | 2 | 0 |
| With JSON on either side | 2953 | 2 | 0 |
| With the text format on either side | 909 | 0 | 0 |

The four skipped tests are of a message in Google's unstable edition, which isn't for
use.
`t/data/conformance/failures.txt` is the list of known failures, and it is empty.

The answers that the runner accepted are saved with their requests in
`t/data/conformance/requests.bin`. The test suite sends those requests again on
every Lisp, where the answers have to be the same octets. ABCL and CMUCL refuse 36
of the 6,727 instead, because those have a character above U+FFFF, which
[these Lisps lack](values.md#text).

To run the runner by hand, build it with `.github/ci/build-conformance-runner.sh`
and give it to `.github/ci/run-conformance.sh`.

## Branches that aren't covered

Every branch is taken on SBCL but these:

- `negative-zero` returning `:-zero`, in a Lisp that has no negative zero. Only
  CLISP takes it.
- `value-bits` with an infinity or NaN and no access to a float's bits. Only
  ECL takes it.
- A schema with a character above U+FFFF, in a Lisp that has none. Only ABCL and
  CMUCL refuse one, in `scan-unicode-escape` and `parse-characters`.
- `read-file-octets` finding fewer octets than the file's size, which takes a
  file that shrinks while it is read.
- `find-in-directory` with a name that its Lisp takes for a wild pathname, such as
<<<<<<< HEAD
  `*.proto`. SBCL and CMUCL take none for one; the other four take this branch.
- `write-code`, which writes the character of an escape sequence, and
  `check-json-escape` with a character above U+FFFF, in a Lisp that has none. Only
  ABCL and CMUCL refuse one.
=======
  `*.proto`. SBCL and CMUCL take none for one; the other five take this branch.
- `find-in-directory` with a directory for which `probe-file` signals an error. Only
  CLISP does.
>>>>>>> build

sb-cover also lists some lines that are not branches: the types of structure
slots, and the lambda lists of functions whose keyword arguments have constants
as defaults.
