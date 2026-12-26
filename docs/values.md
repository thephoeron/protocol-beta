# Numbers and text

## Floating-point values

A `float` field holds a `single-float` and a `double` field a `double-float`,
bit for bit where the Lisp allows it. Some Lisps lack values that the format
has, and there something else stands for them:

| Value | Where it's missing | What stands for it |
|---|---|---|
| infinity, minus infinity, NaN | CLISP | `:infinity`, `:-infinity`, `:nan` |
| negative zero | CLISP | `:-zero` |
| subnormal numbers | CLISP | the exact rational number |

On every Lisp, the four keywords and any real number can be written to a
floating-point field. A number between two floats is written as the nearer one,
and one that is too large for the field is an [`encode-error`][].

[`encode-error`]: conditions.md#encode-error

ECL gives no access to a float's bits, so the payload of a NaN is lost there.

### `classify-float`

**Kind:** function.
**Syntax:** `classify-float value` → `kind`

Says what `value`, a real number or one of the four keywords, is: `:finite`,
`:infinity`, `:-infinity` or `:nan`. It gives the same answer on every Lisp,
whichever way the value is held.

```lisp
(classify-float 1.5)
=> :finite
(classify-float :infinity)
=> :infinity
(classify-float :-zero)
=> :finite
```

## Text

A `string` field holds a string, and is read and written as strict UTF-8 by
[babel][]: no overlong forms and no encoded surrogates. A string that holds half
of a surrogate pair, or a whole one, isn't written: that signals an
[`encode-error`](conditions.md#encode-error).

ABCL and CMUCL have no characters above U+FFFF, which leaves out emoji among
others. There, text with one signals
[`unsupported-character`](conditions.md#unsupported-character), or is read as
octets where the field [doesn't verify its text](messages.md#text-that-isnt-utf-8).
It is never read as another character.

On ABCL, babel's code for UTF-8 runs uncompiled, and slowly: 1 MB of text took 35
seconds to decode, where SBCL took 0.02. If strangers send you messages there,
choose a small [`max-size`](strangers.md#what-is-left-to-you).

[babel]: https://github.com/cl-babel/babel
