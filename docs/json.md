# JSON

Messages can be read from and written as JSON, in the form that Google's
[ProtoJSON format][] gives them and other libraries exchange. It is good for people
and for programs that don't have the schema. Between programs that do,
[`encode-message`](messages.md#encode-message) is smaller, keeps fields that a
program doesn't know, and allows a field to be renamed.

[ProtoJSON format]: https://protobuf.dev/programming-guides/json/

The examples on this page use this schema:

```lisp
(load-schema "tea.proto" :sources '(("tea.proto" "
  syntax = 'proto3';
  package tea_shop;
  import 'google/protobuf/duration.proto';
  enum Leaf { LEAF_UNKNOWN = 0; LEAF_GREEN = 1; }
  message Tea {
    string name = 1;
    Leaf leaf = 2;
    int64 grams_left = 3;
    repeated string notes = 4;
    google.protobuf.Duration steeping = 5;
  }
")))
```

## `encode-json`

**Kind:** function.

**Syntax:** `encode-json message &key max-depth check-required defaults numeric-enums schema-names` → `string`

Returns `message` as a string of JSON. Fields come in order of their numbers and the
entries of a map in order of their keys, with no white space.

| Option | Default | Meaning |
|---|---|---|
| `max-depth` | 100 | how deeply arrays and objects may nest |
| `check-required` | `t` | whether a missing required field is an error |
| `defaults` | `nil` | whether to write fields that can't tell whether they are set, even if they are zero or empty: those with implicit presence, repeated fields and maps |
| `numeric-enums` | `nil` | whether to write enums as numbers |
| `schema-names` | `nil` | whether fields have the names of the schema, such as `grams_left`, instead of `gramsLeft` |

Signals an [`encode-error`](conditions.md#encode-error) if a field holds a value that
it can't, as `encode-message` does, or one that JSON can't show: a string that isn't
UTF-8, an `Any` of an unknown type, a `Value` that is infinite, or a time out of
range. Unknown fields have no name, so they are left out.

```lisp
(encode-json (make-instance 'tea-shop:tea :name "sencha" :leaf :leaf-green :grams-left 250
                                          :steeping (wrap-value 'google.protobuf:duration 90)))
=> "{\"name\":\"sencha\",\"leaf\":\"LEAF_GREEN\",\"gramsLeft\":\"250\",\"steeping\":\"90s\"}"

(encode-json (make-instance 'tea-shop:tea :leaf :leaf-green)
             :defaults t :numeric-enums t :schema-names t)
=> "{\"name\":\"\",\"leaf\":1,\"grams_left\":\"0\",\"notes\":[]}"
```

## `decode-json`

**Kind:** function.

**Syntax:** `decode-json class json &key max-size max-depth unknown-fields check-required` → `message`

Returns the message of `class`, a message class or its name, that `json` stands for.
`json` is a string, or a vector of octets in UTF-8. Signals a
[`decode-error`](conditions.md#decode-error), usually an
[`invalid-text`](conditions.md#invalid-text). Where the text isn't JSON, the error says
at which line and column. Where it is, but doesn't fit the message, the error says in
which field.

| Option | Default | Meaning |
|---|---|---|
| `max-size` | 64 MiB | the most characters or octets to read, or `nil` for no limit |
| `max-depth` | 100 | how deeply arrays and objects may nest |
| `unknown-fields` | `:error` | whether a field that the class doesn't have, or a name that an enum doesn't have, is an `:error`, or left out with `:discard` |
| `check-required` | `t` | whether a missing required field is an error |

```lisp
(tea-shop:grams-left
 (decode-json 'tea-shop:tea "{\"grams_left\": 2.5e2, \"leaf\": 1, \"name\": null}"))
=> 250

(handler-case (decode-json 'tea-shop:tea "{\"name\": \"sencha\",
  \"grammsLeft\": 250}")
  (decode-error (condition) (princ-to-string condition)))
=> "There is no field \"grammsLeft\"."
```

It reads JSON as [RFC 8259][] defines it: no comments, no trailing commas and no
single quotes. A field or a key of a map that comes twice in one object is an error,
though the RFC allows it, because readers disagree about which value counts.

The reading and writing is done by [shasht][], and base 64 by [cl-base64][]. Two things
that JSON allows are refused with `invalid-text` before shasht sees them, because a short
text could otherwise keep it busy for long, or fill the memory:

- **A number with more than 1,000 digits** in a row. The time that shasht takes grows
  with the square of the length.
- **An exponent of more than 3 digits,** not counting the zeros that it starts with.
  Numbers are read exactly, so `1e1000000000` would become an integer of a billion
  digits. No float is larger than `1.8e308`.

[shasht]: https://github.com/yitzchak/shasht
[cl-base64]: https://quickdocs.org/cl-base64

[RFC 8259]: https://datatracker.ietf.org/doc/html/rfc8259

## How values are written

| Type | JSON |
|---|---|
| `int32`, `uint32` and the like | a number |
| `int64`, `uint64` and the like | a number in quotes, because JavaScript would round it |
| `float`, `double` | a number, with the fewest digits that read back as the same value, or `"NaN"`, `"Infinity"` or `"-Infinity"` |
| `bool` | `true` or `false` |
| `string` | a string |
| `bytes` | a string in base 64 |
| an enum | the name of the value in the schema, or [one of its own](#names-of-enum-values), or a number that has no name |
| a message | an object |
| a repeated field | an array |
| a map | an object, whose names are the keys |
| an extension | a field called `[package.name]` |

`decode-json` takes more than this: numbers with or without quotes and in any
notation, enums by number, base 64 with the digits that are safe in a URL and without
padding, and fields by their name in the schema. `null` leaves a field unset.

Google's [well-known types](well-known.md) have forms of their own:

| Type | JSON |
|---|---|
| `Timestamp` | `"2026-12-26T09:30:00.500Z"`; other time zones are read too |
| `Duration` | `"90s"`, `"-0.500s"` |
| `FieldMask` | `"name,gramsLeft"` |
| `Struct`, `ListValue`, `Value` | the object, array or value that they stand for |
| `Int32Value` and the other wrappers | the value they wrap |
| `Any` | the message, with its type URL as `"@type"`; a message with a form of its own goes in `"value"` |

An `Any` can be written and read only if there is a class for its type.

## Names of enum values

From Edition 2026 a schema can choose what JSON calls a value of an enum:

```proto
edition = "2026";
import option "google/protobuf/json_enumvalue_options.proto";

enum Season {
  SEASON_UNKNOWN = 0;
  SEASON_SPRING = 1 [(pb.enumvalue.json).string = "spring"];
}
```

`encode-json` writes `"spring"`, and `decode-json` reads that, `"SEASON_SPRING"` and `1`.
The text format has only the declared name. As with `protoc`, two values can't share a
name, two names of one number need the same one, and a name that is a number has to be the
value's own.
