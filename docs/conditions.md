# Conditions

Every error that PROTOCOL-BETA signals on purpose is a
[`protocol-beta-error`](#protocol-beta-error). Passing the wrong kind of
argument to a function signals a `type-error`, as elsewhere in Lisp.

```
protocol-beta-error
├── decode-error
│   ├── truncated-input
│   ├── invalid-varint
│   ├── invalid-tag
│   ├── invalid-utf-8
│   ├── unsupported-character
│   ├── unknown-field
│   ├── missing-field
│   ├── invalid-text
│   └── limit-exceeded
├── encode-error
├── invalid-value
├── unknown-type
├── invalid-field-definition
└── schema-error
```

## `protocol-beta-error`

**Kind:** condition type, a subtype of `error`.

The superclass of every error the library signals.

## `decode-error`

**Kind:** condition type, a subtype of `protocol-beta-error`.

The octets, or the text, are not a valid encoding of the message asked for. Its
subtypes say why. Input from a stranger can cause no other error than these, so
one handler for `decode-error` is enough.

### `decode-error-position`

**Kind:** reader function of `decode-error`.

The index of the octet where the trouble was found, or of the character in a text. `nil`
for a value in JSON that doesn't fit its field: then only the field is known.

### `decode-error-line`

**Kind:** reader function of `decode-error`.

The line of the text where the trouble was found, from 1, or `nil` for octets and where
the position is `nil`.

### `decode-error-column`

**Kind:** reader function of `decode-error`.

The column of the text where the trouble was found, from 1, or `nil` when
[`decode-error-line`](#decode-error-line) is.

### `decode-error-path`

**Kind:** reader function of `decode-error`.

A list of the names of the fields that were being read, outermost first. It is
empty if the trouble is in the message that was asked for itself.

```lisp
(let ((condition (make-condition 'truncated-input :position 12 :path '(block signature))))
  (list (decode-error-position condition)
        (decode-error-path condition)
        (princ-to-string condition)))
=> (12 (block signature) "The input ends inside a value at octet 12 in field block.signature.")
```

## `truncated-input`

**Kind:** condition type, a subtype of `decode-error`.

The input, or the nested message being read, ends inside a value. A length that
is larger than what is left is reported this way too, before any memory is
allocated for it.

## `invalid-varint`

**Kind:** condition type, a subtype of `decode-error`.

A variable-length integer has more than 64 bits. One that is only longer than
it has to be, up to ten octets, is accepted, as in Google's implementations.

## `invalid-tag`

**Kind:** condition type, a subtype of `decode-error`.

A field's tag has the field number 0 or a wire type that doesn't exist, or takes
more than five octets, or a group ends that was never started.

## `invalid-utf-8`

**Kind:** condition type, a subtype of `decode-error`.

A string field's octets are not valid UTF-8.

## `invalid-text`

**Kind:** condition type, a subtype of `decode-error`.

[JSON](json.md), or [the text format](text-format.md), that isn't well-formed or that
doesn't fit the message asked for: a field that the message doesn't have, a number out
of range, and so on.

### `invalid-text-reason`

**Kind:** reader function of `invalid-text`.

What is wrong, as a sentence without its full stop.

## `unsupported-character`

**Kind:** condition type, a subtype of `decode-error`.

A string field, or a string in a text, has a character above U+FFFF, and this Lisp has
none. Only ABCL and
CMUCL signal it. See [Text](values.md#text).

## `unknown-field`

**Kind:** condition type, a subtype of `decode-error`.

A field that the message's class doesn't have, or a number that a closed enum
doesn't have, when `decode-message` was asked to treat these as errors.

### `unknown-field-number`

**Kind:** reader function of `unknown-field`.

The number of the field.

## `missing-field`

**Kind:** condition type, a subtype of `decode-error`.

A message lacks a required field. This is checked once all the input has been
read, so the position is where it ends.

### `missing-field-name`

**Kind:** reader function of `missing-field`.

The name of the field's slot.

## `limit-exceeded`

**Kind:** condition type, a subtype of `decode-error`.

The input is larger, or its messages are more deeply nested, than the caller
allows.

### `limit-exceeded-kind`

**Kind:** reader function of `limit-exceeded`.

Which limit it was: `:size` or `:depth`.

### `limit-exceeded-limit`

**Kind:** reader function of `limit-exceeded`.

The limit that was in force: a number of octets or of levels.

## `encode-error`

**Kind:** condition type, a subtype of `protocol-beta-error`.

A message can't be encoded: a field holds a value that it can't, a required one
isn't set, two members of a `oneof` are, or the result would pass a limit.

### `encode-error-value`

**Kind:** reader function of `encode-error`.

The value that can't be encoded.

### `encode-error-path`

**Kind:** reader function of `encode-error`.

A list of the names of the fields that were being written, outermost first.

### `encode-error-reason`

**Kind:** reader function of `encode-error`.

What is wrong, as a phrase.

## `invalid-value`

**Kind:** condition type, a subtype of `protocol-beta-error`.

One of Google's [well-known types](well-known.md) can't hold a value, or a message
of one holds something that is no valid value of its type.

### `invalid-value-value`

**Kind:** reader function of `invalid-value`.

The value that can't be held, or the message that holds it.

### `invalid-value-reason`

**Kind:** reader function of `invalid-value`.

What is wrong, as a phrase.

## `unknown-type`

**Kind:** condition type, a subtype of `protocol-beta-error`.

The message in an [`Any`](well-known.md#any) is of a type for which there is no
class.

### `unknown-type-name`

**Kind:** reader function of `unknown-type`.

The full name of the type, or `nil` if the `Any` doesn't say.

## `invalid-field-definition`

**Kind:** condition type, a subtype of `protocol-beta-error`.

A message class was defined with slots that don't describe valid fields, or an
enum with values that it can't have. A field whose type isn't defined signals it
when the field is first used.

### `invalid-field-definition-class-name`

**Kind:** reader function of `invalid-field-definition`.

The name of the message class or the enum, or `nil` if it isn't known, as when a field is
used whose type isn't defined.

### `invalid-field-definition-slot-name`

**Kind:** reader function of `invalid-field-definition`.

The name of the slot or the extension, or `nil` if no single one is at fault.

### `invalid-field-definition-reason`

**Kind:** reader function of `invalid-field-definition`.

What is wrong, as a phrase.

## `schema-error`

**Kind:** condition type, a subtype of `protocol-beta-error`.

A `.proto` file can't be found or read, or isn't valid. The first error ends the
work: the library doesn't collect several, as `protoc` does. [Schemas](schemas.md)
says what is checked.

```lisp
(princ-to-string (make-condition 'schema-error :file "token.proto" :line 3 :column 12
                                               :reason "Expected \";\"."))
=> "token.proto:3:12: Expected \";\"."
```

### `schema-error-file`

**Kind:** reader function of `schema-error`.

The name of the file, as a string, or `nil`.

### `schema-error-line`

**Kind:** reader function of `schema-error`.

The line where the trouble was found, counted from 1. It is `nil` if the trouble
isn't in one place, as when the file is missing.

### `schema-error-column`

**Kind:** reader function of `schema-error`.

The column where the trouble was found, counted from 1 in octets, or `nil`. A tab
counts as one.

### `schema-error-reason`

**Kind:** reader function of `schema-error`.

What is wrong, as a string that holds a sentence or two. The wording may change
from one version to the next.
