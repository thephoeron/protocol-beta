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

A `string` field holds a string, and is read and written as strict UTF-8: no
overlong forms and no encoded surrogates. On a Lisp whose characters stop at 16
bits (ABCL and CMUCL), a character above U+FFFF is held as a surrogate pair, as
is usual there, and is written as the one character it stands for.
