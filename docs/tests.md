# Tests

The suite is written with [cl-falsify][]. Each test states a claim that a
result could contradict. Tests of general claims draw 300 random cases, enough
to put the rate of failure below 1 in 100 with 95% confidence.

[cl-falsify]: https://github.com/thephoeron/cl-falsify

```common-lisp
(asdf:test-system "protocol-beta")
```

It runs on seven Lisps in GitHub Actions. Three scripts do the rest, each run
from the repository's root:

- `t/tools/run-tests.lisp` runs the suite in any Lisp, as a script. On
  LispWorks for Windows: `lw81.exe -build t/tools/run-tests.lisp`.
- `t/tools/coverage.lisp` measures branch coverage on SBCL, and lists each
  line that isn't covered.
- `t/tools/deliberate-breaks.lisp` breaks the library in the ways that
  `t/tools/breaks.sexp` lists, one at a time, and checks that the tests notice.

## Branches that aren't covered

Every branch is taken on SBCL but these:

- `negative-zero` returning `:-zero`, in a Lisp that has no negative zero. Only
  CLISP takes it.
- `value-bits` with an infinity or NaN and no access to a float's bits. Only
  ECL takes it.

sb-cover also lists some lines that are not branches: the types of structure
slots, and the lambda lists of functions whose keyword arguments have constants
as defaults.
